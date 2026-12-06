import base64, pathlib, re

root = pathlib.Path(__file__).parent
tpl = (root / "template.html").read_text(encoding="utf-8")


def data_uri(p: pathlib.Path) -> str:
    b = base64.b64encode(p.read_bytes()).decode()
    return "data:image/jpeg;base64," + b


html = tpl.replace("__REF__", data_uri(root / "ref.jpg")).replace("__CUR__", data_uri(root / "cur.jpg"))
out = root / "dial_tuner.html"
out.write_text(html, encoding="utf-8")
print("built", out, round(len(html) / 1024), "KB")
