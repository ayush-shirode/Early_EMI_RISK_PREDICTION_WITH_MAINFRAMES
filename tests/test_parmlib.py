"""PARMLIB members read by the mainframe-native programs (fixed columns, safe defaults)."""
import re

from tests.conftest import ROOT

PARMLIB = ROOT / "mainframe" / "parmlib"
FEATURES = 27  # 25 numeric FEATREC fields + 2 employment-type flags (see REASONS)


def members(name: str) -> list[str]:
    return [l for l in (PARMLIB / name).read_text().splitlines() if l and not l.startswith("*")]


def test_every_feature_has_both_reason_texts():
    codes = {}
    for line in members("REASONS"):
        code, text = line[:3], line[4:]
        assert re.fullmatch(r"[HL]\d\d", code), line
        assert line[3] == " " and 0 < len(text.rstrip()) <= 30, line
        codes[code] = text
    assert set(codes) == {f"{d}{n:02d}" for d in "HL" for n in range(1, FEATURES + 1)}


def test_alert_defaults_never_mail_real_people():
    cfg = dict(l.split("=", 1) for l in members("ALERTCFG"))
    assert cfg["EMAIL"] == "N"
    assert cfg["OVERRIDE"] == "Y"
    assert cfg["ALERTTO"].upper().endswith("@EXAMPLE.COM")
    assert cfg["MAILFROM"].upper().endswith("@EXAMPLE.COM")
    for k in ("HIGHPROB", "MEDPROB", "JUMP"):
        assert 0 < float(cfg[k]) < 1
    assert float(cfg["MEDPROB"]) < float(cfg["HIGHPROB"])
    assert int(cfg["COOLDOWN"]) > 0 and int(cfg["MAXMAIL"]) > 0


def test_mail_templates_have_subject_and_body_per_type():
    seen = {}
    for line in members("MAILTPL"):
        typ, kind = line[:4].strip(), line[5]
        assert line[4] == " " and line[6:7] in ("", " "), line
        seen.setdefault(typ, set()).add(kind)
    assert seen == {"ESC": {"S", "B"}, "DUE": {"S", "B"}, "MISS": {"S", "B"}}


def test_scenario_lines_use_fixed_columns():
    types = {"JOBLOSS", "SALDELAY", "RATEHIKE", "SPENDUP"}
    lines = (PARMLIB / "SCENARIO").read_text().splitlines()
    active = [l for l in lines if l and not l.startswith("*")]
    examples = [l[1:] for l in lines if l.startswith("*") and l[1:9].strip() in types]
    assert active
    for line in active + examples:
        assert line[0:8].strip() in types, line
        assert line[9:14].isdigit() and line[15:20].isdigit(), line
        assert line[21:25].strip() in {"CITY", "EMP", "LTYP", "ALL"}, line
        assert re.fullmatch(r"\d{3}\.\d\d", line[47:53]), line
