"""Fixed bytes and timestamps to keep Terraform plans repeatable."""
from zipfile import ZipFile, ZipInfo
from pathlib import Path

root = Path(__file__).resolve().parent
(root / ".private").mkdir(mode=0o700, exist_ok=True)
with ZipFile(root / ".private" / "probe.zip", "w") as archive:
    item = ZipInfo("probe.py")
    item.external_attr = 0o100644 << 16
    archive.writestr(item, (root / "probe.py").read_bytes())
