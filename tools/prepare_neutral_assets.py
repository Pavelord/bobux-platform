"""Prepare the bundled original/redistributable public neutral resources.
No network, no private game asset pack, no audio. Native bridge must be built
from the pinned source dependencies (see native/luau_bridge/README.md).
"""
from pathlib import Path, PurePosixPath
import hashlib,json,shutil
root=Path(__file__).resolve().parents[1]; source=root/"public_assets"
manifest=json.loads((source/"manifest.json").read_text(encoding="utf8"))
allowed={"assets","addons","Roblox-Materials","obby1","obby2","images","launcher","icon.svg"}
exts={".png",".jpg",".jpeg",".svg",".glb",".ttf",".txt",".json",""}
def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
verified=[]
for row in manifest["files"]:
    path=row["path"];rel=PurePosixPath(path)
    if rel.is_absolute() or not rel.parts or rel.parts[0] not in allowed or any(x in (".","..","") for x in rel.parts) or "\\" in path or ":" in path or rel.suffix.lower() not in exts:
        raise SystemExit("Unexpected neutral path: "+path)
    if row["category"] not in ("original-neutral-fallback","licensed-local"):raise SystemExit("Unexpected rights classification: "+path)
    src=source/"resources"/path;dst=root/path
    assert src.is_file() and not src.is_symlink() and src.resolve().is_relative_to(source.resolve())
    assert dst.resolve().is_relative_to(root.resolve()) and not dst.is_symlink()
    assert src.stat().st_size==row["size"] and sha(src)==row["sha256"]
    if dst.exists() and (not dst.is_file() or sha(dst)!=row["sha256"]):
        raise SystemExit("Refusing to overwrite differing asset: "+path)
    verified.append((src,dst))
for src,dst in verified:
    if dst.exists():continue
    dst.parent.mkdir(parents=True,exist_ok=True)
    with src.open("rb") as f,dst.open("xb") as g: shutil.copyfileobj(f,g)
print("Prepared",len(verified),"verified bundled original/redistributable neutral resources; no audio.")
