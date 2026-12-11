"""Offline validation of the native z/OS ISPF application artifacts."""
import re

from tests.conftest import ROOT

MF = ROOT / "mainframe"


def test_ispf_panels_have_valid_sections_and_80_col_body():
    panels = sorted((MF / "panels").iterdir())
    assert len(panels) >= 15
    for p in panels:
        text = p.read_text()
        assert ")BODY" in text and ")PROC" in text and ")END" in text, p.name
        in_body = False
        for n, line in enumerate(text.splitlines(), 1):
            if line.startswith(")BODY"):
                in_body = True
                continue
            if line.startswith((")MODEL", ")INIT", ")REINIT", ")PROC", ")END")):
                in_body = line.startswith(")MODEL")
                continue
            if in_body:
                assert len(line) <= 79, f"{p.name}:{n} body line is {len(line)} cols"


def test_ewsprim_menu_targets_exist():
    prim = (MF / "panels" / "EWSPRIM").read_text()
    panel_names = {p.name for p in (MF / "panels").iterdir()}
    rexx_names = {r.stem.upper() for r in (MF / "rexx").iterdir()}
    for m in re.finditer(r"PANEL\(([A-Z0-9]+)\)", prim):
        assert m.group(1) in panel_names
    for m in re.finditer(r"CMD\(%([A-Z0-9]+)\)", prim):
        assert m.group(1) in rexx_names


def test_rexx_panel_and_message_references_exist():
    panel_names = {p.name for p in (MF / "panels").iterdir()}
    skel_names = {s.name for s in (MF / "skels").iterdir()}
    msg_text = "\n".join(m.read_text() for m in (MF / "msgs").iterdir())
    msg_ids = set(re.findall(r"^(EWS\d{3})\s", msg_text, re.M))

    for r in (MF / "rexx").iterdir():
        txt = r.read_text()
        for m in re.finditer(r"PANEL\(([A-Z0-9]+)\)", txt):
            assert m.group(1) in panel_names, f"{r.name}: missing panel {m.group(1)}"
        for m in re.finditer(r"MSG\((EWS\d{3})\)", txt):
            assert m.group(1) in msg_ids, f"{r.name}: missing msg {m.group(1)}"
        for m in re.finditer(r'sub_skel\s+"([A-Z0-9]+)"', txt):
            assert m.group(1) in skel_names, f"{r.name}: missing skel {m.group(1)}"
        for m in re.finditer(r'"FTINCL ([A-Z0-9]+)"', txt):
            assert m.group(1) in skel_names, f"{r.name}: missing skel {m.group(1)}"
        for m in re.finditer(r"CMD\(%([A-Z0-9]+)", txt):
            assert (MF / "rexx" / f"{m.group(1)}.rexx").exists(), f"{r.name}: missing exec {m.group(1)}"


def test_ewsksdsv_is_compiled():
    assert "EWSKSDSV" in (MF / "jcl" / "EWSCOMP.jcl").read_text()


def test_each_message_is_in_the_member_ispf_searches():
    # ISPF finds message EWSnnn in member EWSnn (the ID without its last digit).
    for m in (MF / "msgs").iterdir():
        for mid in re.findall(r"^(EWS\d{3})\s", m.read_text(), re.M):
            assert mid[:5] == m.name, f"{mid} is in member {m.name}, ISPF looks in {mid[:5]}"


def test_controllers_that_tailor_sysuid_skeletons_set_sysuid():
    # File Tailoring replaces &SYSUID with an ISPF variable, so the exec must set it.
    uses = {s.name for s in (MF / "skels").iterdir() if "&SYSUID" in s.read_text()}
    for r in (MF / "rexx").iterdir():
        txt = r.read_text()
        if "FTINCL" in txt and (uses & set(re.findall(r"[A-Z0-9]{5,8}", txt)) or "sub_skel" in txt):
            assert re.search(r"^\s*sysuid\s*=\s*userid\(\)", txt, re.M), r.name


def test_new_programs_are_compiled():
    for prog in ("EWSPRBC",):
        assert (MF / "cobol" / f"{prog}.cbl").exists()
        for f in (MF / "jcl" / "EWSCOMP.jcl", MF / "skels" / "EWSCOMP"):
            assert f"SRC={prog}" in f.read_text(), f.name


def test_probe_mail_step_only_runs_when_selected():
    skel = (MF / "skels" / "EWSPROBJ").read_text()
    sel = skel.index(")SEL &PMAIL = Y")
    assert skel.index("SYSOUT=(&PSMCLS,&PSMWTR)") > sel
    assert skel.index(")ENDSEL") > skel.index("QUIT")
    assert "CSSMTP" not in (MF / "jcl" / "EWSPROBJ.jcl").read_text().split("//STEP010")[1]
