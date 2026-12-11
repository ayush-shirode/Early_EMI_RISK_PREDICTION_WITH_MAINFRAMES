"""Write the plain JCL and the ISPF skeleton of a job from one template.

Developer convenience only: the mainframe never runs this. Templates live in
tools/jcltpl/<NAME>; files starting with '_' are fragments.
  {{CARD}}                 the JOB card
  {{V:name:default}}       a value: the JCL gets // SET name=default and &name,
                           the skeleton gets the ISPF variable &Pname
  {{INCLUDE:_FRAG}}        the lines of a fragment
  {{SEL:name}} ... {{ENDSEL}}
                           lines kept only when &Pname = Y: an ISPF )SEL block in
                           the skeleton, commented out (//*) in the plain JCL
    python tools/jclgen.py            # regenerate all
"""
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
TPL = ROOT / "tools" / "jcltpl"
SKEL_DEFAULT = ")DEFAULT )&?^{~}\n"


def expand(text: str) -> str:
    return re.sub(r"^\{\{INCLUDE:(\w+)\}\}\n", lambda m: expand((TPL / m.group(1)).read_text()),
                  text, flags=re.M)


def render(name: str, text: str, skel: bool) -> str:
    text = expand(text)
    vars_: dict[str, str] = {}
    for k, v in re.findall(r"\{\{V:(\w+):([^}]*)\}\}", text):
        if v or k not in vars_:
            vars_[k] = v
    if skel:
        card = f"//{name:<8} JOB CLASS=&PCLS,MSGLEVEL=(1,0),NOTIFY=&ZUSER"
        sets = ""
        body = re.sub(r"\{\{V:(\w+):[^}]*\}\}", lambda m: f"&P{m.group(1)}", text)
        body = re.sub(r"^\{\{SEL:(\w+)\}\}$", lambda m: f")SEL &P{m.group(1)} = Y", body, flags=re.M)
        body = re.sub(r"^\{\{ENDSEL\}\}$", ")ENDSEL", body, flags=re.M)
        # File Tailoring treats < | > (conditional text) and ! (tab) as special;
        # JCL needs them (IF RC <= 4), so move FT's special characters elsewhere.
        body = SKEL_DEFAULT + body
    else:
        card = f"//{name:<8} JOB CLASS=7,MSGLEVEL=(1,0),NOTIFY=&SYSUID"
        sets = "".join(f"//{'S' + k:<8} SET {k}={v}\n" for k, v in vars_.items())
        if sets:
            # JCL symbols reach in-stream data (DD *,SYMBOLS=JCLONLY) only when exported
            sets = "//         EXPORT SYMLIST=*\n" + sets
        body = re.sub(r"\{\{V:(\w+):[^}]*\}\}", lambda m: f"&{m.group(1)}", text)
        body = body.replace("DD *\n", "DD *,SYMBOLS=JCLONLY\n")
        out, off = [], False
        for line in body.splitlines():
            if re.fullmatch(r"\{\{SEL:\w+\}\}", line):
                off = True
                out.append("//* --- OPTIONAL STEP, REMOVE //* TO USE IT ---")
                continue
            if line == "{{ENDSEL}}":
                off = False
                continue
            out.append(("//*" + line[2:] if line.startswith("//") else "//* " + line) if off else line)
        body = "\n".join(out) + "\n"
    lines = body.replace("{{CARD}}\n", card + "\n" + sets, 1)
    for n, line in enumerate(lines.splitlines(), 1):
        assert len(line) <= 71, f"{name}:{n} has {len(line)} columns: {line}"
        assert "{{" not in line, f"{name}:{n} unexpanded: {line}"
    return lines


def main() -> None:
    for t in sorted(TPL.iterdir()):
        if t.name.startswith("_"):
            continue
        text = t.read_text()
        (ROOT / "mainframe" / "jcl" / f"{t.name}.jcl").write_text(render(t.name, text, False))
        (ROOT / "mainframe" / "skels" / t.name).write_text(render(t.name, text, True))
        print("generated", t.name)


if __name__ == "__main__":
    main()
