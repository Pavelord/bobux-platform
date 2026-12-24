"""Prepare a local build using already-authorized release resource inputs.

This does NOT download or extract from the network, access credentials, copy
scripts, copy a user profile, or authorize redistribution. A separately
authorized exact input pack is required; no licensed art or audio is bundled.
"""
import argparse, hashlib, json, pathlib, shutil, sys
p=argparse.ArgumentParser()
p.add_argument("--asset-root",required=True,type=pathlib.Path)
p.add_argument("--project",type=pathlib.Path,default=pathlib.Path(__file__).resolve().parents[1])
args=p.parse_args()
root=args.asset_root.resolve(); project=args.project.resolve()
manifest=json.loads((project/"asset-prep-manifest.json").read_text(encoding="utf8"))
assert root.is_dir() and project.is_dir() and root != project
allowed_roots={"assets","maps","Roblox-Materials","images","files","obby1","obby2","addons","launcher"}
blocked_suffix={".mp3",".ogg",".wav",".ogv",".m4a",".flac",".gd",".py",".lua",".luau",".js",".mjs",".ps1",".sh",".cfg",".godot",".gdshader",".gdextension",".tscn",".env",".key",".pem",".db",".sqlite",".exe",".zip",".tmp",".map",".exp",".lib",".obj.import"}
def sha(path):
    h=hashlib.sha256()
    with path.open("rb") as f:
        for data in iter(lambda:f.read(1024*1024),b""):h.update(data)
    return h.hexdigest()
def safe(root,path):
    rel=pathlib.PurePosixPath(path)
    if rel.is_absolute() or any(s in {".","..",""} for s in rel.parts) or not rel.parts or "\\" in path or ":" in path:
        raise ValueError("Unsafe relative input path")
    f=root.joinpath(*rel.parts)
    if not f.resolve().is_relative_to(root) or any(a.is_symlink() for a in [f,*f.parents] if a!=root and a.is_relative_to(root)):
        raise ValueError("Unsafe symlink or reparse escape: "+path)
    return f
# Validate all inputs and destinations before any asset copying.
verified=[]
for entry in manifest["files"]:
    rel=entry["path"]; parts=pathlib.PurePosixPath(rel).parts
    if not parts or parts[0] not in allowed_roots:raise ValueError(rel)
    if any(x in rel.lower() for x in ("/characters/","/recovery/","/video/","secret","credential","/session/","/diagnostics/","/account_badges/")):raise ValueError("Excluded content: "+rel)
    ext=pathlib.PurePosixPath(rel).suffix.lower()
    if ext in blocked_suffix:raise ValueError("Executable/source/audio input refused: "+rel)
    if ext in {".dll",".so"} and not rel.startswith("addons/luaAPI/bin/libbobuxluau."):raise ValueError("Unreviewed native input")
    src=safe(root,rel); dst=safe(project,rel)
    if not src.is_file() or src.stat().st_size!=entry["size"] or sha(src)!=entry["sha256"]:
        raise SystemExit("Missing or wrong authorized resource: "+rel)
    if dst.exists() and (not dst.is_file() or sha(dst)!=entry["sha256"]):
        raise SystemExit("Refusing to overwrite differing source/resource: "+rel)
    verified.append((src,dst,entry["sha256"]))
for src,dst,digest in verified:
    if dst.exists():continue
    dst.parent.mkdir(parents=True,exist_ok=True)
    # Exclusive create prevents overwriting files while a second task runs.
    with src.open("rb") as f,dst.open("xb") as g:shutil.copyfileobj(f,g,1024*1024)
    if sha(dst)!=digest:raise SystemExit("Resource changed during preparation: "+dst.relative_to(project).as_posix())
print(f"Prepared {len(verified)} verified locally authorized resources. No audio, private skin, profiles, source or secrets copied.")
