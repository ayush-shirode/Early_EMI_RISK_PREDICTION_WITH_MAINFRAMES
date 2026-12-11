"""Static checks of the mainframe-native EWS (ISPF, skeletons, JCL, installer).

Each rule here stands for a fault that ISPF, File Tailoring or JES only reports
at run time on z/OS (found there by the EWSIVP job), so it is caught before upload.
"""
import re
import subprocess

import pytest

from tests.conftest import ROOT
from tools import jclgen

MF = ROOT / "mainframe"
VER_TYPES = {"ALPHA", "ALPHAB", "BIT", "DBCS", "DSNAME", "DSNAMEF", "DSNAMEFM", "DSNAMEPQ",
             "DSNAMEQ", "EBCDIC", "ENUM", "FILEID", "HEX", "IDATE", "INCLUDE", "ITIME", "JDATE",
             "JSTD", "LEN", "LIST", "LISTV", "LISTVX", "LISTX", "MIX", "NAME", "NAMEF", "NUM",
             "PICT", "PICTCN", "RANGE", "STDDATE", "STDTIME"}


def panel_fields(text: str) -> list[str]:
    """Names of the input/output fields in )BODY and )MODEL."""
    attrs = set()
    for line in text.split(")BODY")[0].splitlines():
        m = re.match(r"\s+(\S)\s+TYPE\((INPUT|OUTPUT)\)", line)
        if m:
            attrs.add(m.group(1))
    names, section = [], None
    for line in text.splitlines():
        if line.startswith(")"):
            section = line.split()[0]
            continue
        if section in (")BODY", ")MODEL"):
            for ch in attrs:
                names += re.findall(re.escape(ch) + r"([A-Z#@$][A-Z0-9#@$]*)", line)
    return names


@pytest.mark.parametrize("panel", sorted(p.name for p in (MF / "panels").iterdir()))
def test_panel_fields_are_valid_ispf_names(panel):
    names = [n for n in panel_fields((MF / "panels" / panel).read_text()) if n != "Z"]
    for n in names:
        assert len(n) <= 8, f"{panel}: field {n} is longer than 8 (ISPP126)"
    dups = {n for n in names if names.count(n) > 1}
    assert not dups, f"{panel}: duplicate fields {dups} (ISPP125)"


@pytest.mark.parametrize("panel", sorted(p.name for p in (MF / "panels").iterdir()))
def test_panel_ver_types_exist(panel):
    for m in re.finditer(r"VER\s*\(&\w+,(?:NB,)?(\w+)", (MF / "panels" / panel).read_text()):
        assert m.group(1) in VER_TYPES, f"{panel}: VER type {m.group(1)} (ISPP180)"


def test_popup_windows_fit_their_body():
    for p in (MF / "panels").iterdir():
        text = p.read_text()
        m = re.search(r"\)BODY WINDOW\((\d+),(\d+)\)", text)
        if not m:
            continue
        width = int(m.group(1))
        body = text.split(m.group(0))[1].split("\n)")[0].splitlines()[1:]
        for n, line in enumerate(body, 1):
            assert len(line) <= width, f"{p.name}: body line {n} wider than WINDOW (ISPP353)"


def test_rexx_variables_shown_on_panels_fit_ispf():
    # a REXX variable that a panel shows must also be a valid ISPF name
    for r in (MF / "rexx").iterdir():
        text = re.sub(r'",\s*\n\s*"', " ", r.read_text())  # REXX continuation
        for m in re.finditer(r'"(?:VGET|VPUT) \(([^)]*)\)', text):
            for name in m.group(1).split():
                assert len(name) <= 8, f"{r.name}: ISPF variable {name}"


@pytest.mark.parametrize("skel", sorted(p.name for p in (MF / "skels").iterdir()))
def test_skeletons_move_the_file_tailoring_special_characters(skel):
    # by default < | > start conditional text and ! is a tab: IF (RC <= 4) would break
    lines = (MF / "skels" / skel).read_text().splitlines()
    assert lines[0] == ")DEFAULT )&?^{~}", skel
    for n, line in enumerate(lines[1:], 2):
        assert not re.search(r"[\^{~}]", line), f"{skel}:{n} uses a File Tailoring character"


def test_generated_jcl_and_skeletons_match_their_templates():
    for t in (ROOT / "tools" / "jcltpl").iterdir():
        if t.name.startswith("_"):
            continue
        text = t.read_text()
        assert (MF / "jcl" / f"{t.name}.jcl").read_text() == jclgen.render(t.name, text, False), \
            f"{t.name}.jcl is stale: run python tools/jclgen.py"
        assert (MF / "skels" / t.name).read_text() == jclgen.render(t.name, text, True), \
            f"skeleton {t.name} is stale: run python tools/jclgen.py"


def test_jcl_with_set_symbols_exports_them_for_instream_data():
    for j in (MF / "jcl").glob("*.jcl"):
        text = j.read_text()
        if re.search(r"^//\S*\s+SET ", text, re.M) and "SYMBOLS=JCLONLY" in text:
            assert "EXPORT SYMLIST=*" in text, j.name


def test_every_cobol_program_is_compiled_and_deployed():
    progs = {p.stem.upper() for p in (MF / "cobol").glob("*.cbl")}
    for f in (MF / "jcl" / "EWSCOMP.jcl", MF / "skels" / "EWSCOMP"):
        compiled = set(re.findall(r"SRC=(\w+)", f.read_text()))
        assert compiled == progs, f"{f.name}: {progs ^ compiled}"
    ivp = (MF / "rexx" / "EWSIVP.rexx").read_text()
    for p in progs:
        assert p in ivp, f"EWSIVP does not check load module {p}"


def test_ewsprim_offers_every_option():
    prim = (MF / "panels" / "EWSPRIM").read_text()
    for opt, target in [("9", "EWSSIM"), ("A", "EWSALRT"), ("0", "EWSCFG")]:
        assert f"{opt},'CMD(%{target})'" in prim


def test_alert_send_lines_fit_tso_batch_columns():
    # TSO reads only columns 1-72 of SYSTSIN: '  SEND ''' + 44 + ''' USER(' + 8 + ')'
    src = (MF / "cobol" / "EWSALERT.cbl").read_text()
    for m in re.finditer(r"WS-MSG\(1:(\d+)\)", src):
        assert 2 + 6 + int(m.group(1)) + 7 + 8 + 1 <= 72


def test_installer_contains_every_member(tmp_path):
    out = subprocess.run(["sh", str(ROOT / "tools" / "mkinstall.sh")], capture_output=True,
                         text=True, check=True).stdout
    assert "members" in out
    jcl = (ROOT / "build" / "EWSINST.jcl").read_text()
    added = set(re.findall(r"^\./ ADD NAME=(\w+)$", jcl, re.M))
    for folder in ("cobol", "copybooks", "sortcntl", "rexx", "jcl", "panels", "msgs",
                   "skels", "parmlib"):
        for f in (MF / folder).iterdir():
            assert f.name.split(".")[0].upper() in added, f"{folder}/{f.name} missing"
    assert jcl.count("./ ENDUP") == 9
    for line in jcl.splitlines():
        assert len(line) <= 80
        if line.startswith("//") and not line.startswith("//*"):
            pass
    assert "EWS.JCL(EWSCOMP)" in jcl and "SYSOUT=(*,INTRDR)" in jcl


def test_jobs_stay_light_on_the_shared_system():
    # IBM Z Xplore asked for fewer GDG generations and less compiler output
    for f in list((MF / "jcl").iterdir()) + list((MF / "skels").iterdir()):
        text = f.read_text()
        for limit in re.findall(r"LIMIT\((\d+)\)", text):
            assert int(limit) <= 7, f"{f.name}: GDG LIMIT({limit})"
        assert "MSGLEVEL=(1,1)" not in text, f"{f.name}: full allocation messages"
        for m in re.finditer(r"EXEC IGYWCL,SRC=\w+(,?)", text):
            assert m.group(1) == ",", f"{f.name}: compile without the short-listing PARM"
        assert "SPACE=(TRK,(150" not in text, f.name
    assert "CLN900" in (MF / "jcl" / "EWSDAILY.jcl").read_text()
    assert "CLN900" in (MF / "jcl" / "EWSTRNJ.jcl").read_text()
    assert 'n > 7 then' in (MF / "rexx" / "EWSSIM.rexx").read_text()
    assert 'sleep 15' in (MF / "rexx" / "EWSRUN.rexx").read_text()
    assert "WS-DAYS > 7" in (MF / "cobol" / "EWSNEXT.cbl").read_text()


def test_cobol_stays_inside_column_72():
    # columns 73-80 are the sequence area: code there is silently ignored
    for c in (MF / "cobol").glob("*.cbl"):
        for n, line in enumerate(c.read_text().splitlines(), 1):
            assert len(line) <= 72, f"{c.name}:{n} has {len(line)} columns"


def test_batch_jobs_need_no_rexx():
    # the batch pipeline is JCL + COBOL; TSO is used only for TSO SEND (ALR110)
    for j in ("EWSINIT", "EWSTRNJ", "EWSDAILY", "EWSBATCH", "EWSRUNJ"):
        text = (MF / "jcl" / f"{j}.jcl").read_text()
        assert "SYSEXEC" not in text and "%EWS" not in text, j
        steps = re.findall(r"^//(\w+)\s+EXEC PGM=IKJEFT1B", text, re.M)
        assert steps in ([], ["ALR110"]), f"{j}: TSO steps {steps}"
    assert not (MF / "rexx" / "EWSRECON.rexx").exists()


def ewsnext_tailor(jcl: str, asof: str, email: str, left: int) -> list[str]:
    """The line rules of EWSNEXT 4000-TAILOR, to check EWSDAILY still fits them."""
    out, opt, seen_asof, seen_opt = [], False, False, False
    for line in jcl.splitlines():
        line = line.ljust(80)
        if line[:8] == "//SASOF ":
            line, seen_asof = f"//SASOF    SET ASOF={asof}", True
        elif line.startswith("//* --- OPTIONAL STEP, REMOVE //* TO USE IT"):
            seen_opt, opt = True, email == "Y"
        elif opt:
            if line[:3] == "//*" and line[3] != " ":
                line = "//" + line[3:]
            else:
                opt = False
        out.append(line.rstrip())
    assert seen_asof and seen_opt
    if left:
        out += ["//IF950    IF (RC <= 4 & ABEND = FALSE) THEN",
                f"//NXT950   EXEC PGM=EWSNEXT,PARM='{left}'"]
    return out


def test_ewsdaily_fits_what_ewsnext_tailors():
    jcl = (MF / "jcl" / "EWSDAILY.jcl").read_text()
    src = (MF / "cobol" / "EWSNEXT.cbl").read_text()
    lines = jcl.splitlines()
    assert lines[0].startswith("//EWSDAILY ")
    assert len(lines) + 11 <= 1000 and "OCCURS 1000" in src
    for prefix in ("//SASOF ", "//SSMTPCLS ", "//SSMTPWTR "):
        assert sum(ln.startswith(prefix) for ln in lines) == 1, prefix
        assert f"= '{prefix}'" in src, f"EWSNEXT does not look for {prefix}"
    assert "'//* --- OPTIONAL STEP, REMOVE //* TO USE IT'" in src
    assert "--- OPTIONAL STEP, REMOVE //* TO USE IT" in jcl

    quiet = ewsnext_tailor(jcl, "20260105", "N", 0)
    assert "//SASOF    SET ASOF=20260105" in quiet
    assert not any(ln.startswith("//ALR120") for ln in quiet)

    mail = ewsnext_tailor(jcl, "20260105", "Y", 2)
    body = "\n".join(mail)
    for stmt in ("//IF210    IF (RC <= 4) THEN", "//ALR120   EXEC PGM=IEBGENER",
                 "//SYSUT2   DD SYSOUT=(&SMTPCLS,&SMTPWTR)", "//IF210E   ENDIF",
                 "//* MAILOUT TO THE CSSMTP"):
        assert stmt in body, stmt
    assert "//*IF210" not in body
    # the comments after the optional block stay comments
    assert "//* WORK FILES ARE NOT KEPT" in body
    assert mail[-1] == "//NXT950   EXEC PGM=EWSNEXT,PARM='2'"


def test_runj_starts_the_chain_with_the_same_dds_as_nxt950():
    runj = (MF / "jcl" / "EWSRUNJ.jcl").read_text()
    src = (MF / "cobol" / "EWSNEXT.cbl").read_text()
    for dd in ("STEPLIB", "SYSOUT", "CLOCKIN", "CFGIN", "JCLIN", "JCLOUT"):
        assert re.search(rf"^//{dd}\s+DD ", runj, re.M), f"EWSRUNJ lacks {dd}"
        assert f"'//{dd}" in src, f"NXT950 lacks {dd}"
    assert "EXEC PGM=EWSNEXT,PARM='&DAYS'" in runj
    assert "SYSOUT=(*,INTRDR)" in runj
