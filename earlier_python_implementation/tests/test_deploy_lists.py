"""The off-host deployer (pipeline/actions.py) knows every mainframe program and library."""
from pipeline import actions
from pipeline.config import Names
from tests.conftest import REPO

MF = REPO / "mainframe"


def test_deployer_compiles_every_cobol_program():
    progs = {p.stem.upper() for p in (MF / "cobol").glob("*.cbl")}
    assert progs == set(actions.PROGRAMS)


def test_deployer_allocates_and_uploads_every_ispf_library():
    n = Names("Z72230")
    lib_names = {l["name"] for l in n.libraries()}
    for expected in (n.PANELS, n.MSGS, n.SKELS, n.TABLES, n.PARMLIB):
        assert expected in lib_names
    for k in ("panels", "msgs", "skels", "parmlib"):
        assert k in actions.SOURCE_STEPS
    for lib in n.libraries():
        if lib["source"]:
            assert (MF / lib["source"]).is_dir(), lib["source"]
