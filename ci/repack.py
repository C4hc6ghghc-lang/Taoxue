"""Repackage one existing Taoxue Actions IPA for file transfer, without Xcode."""
import argparse
import hashlib
import plistlib
import shutil
import struct
import tempfile
from pathlib import Path, PurePosixPath
from zipfile import ZIP_DEFLATED, ZIP_STORED, ZipFile, ZipInfo


def require(ok, message):
    if not ok:
        raise ValueError(message)


def repack(source, target):
    require(target.suffix == ".ipa" and target.name.isascii(), "请使用简短英文文件名，例如 TX16.ipa。")
    outer = target.with_suffix(".zip")
    require(not target.exists() and not outer.exists(), "输出文件已存在，请换一个名字。")
    target.parent.mkdir(exist_ok=True, parents=True)
    with tempfile.TemporaryDirectory(dir=target.parent) as folder:
        ipa = Path(folder) / target.name
        wrapper = Path(folder) / outer.name
        root = "Payload/Taoxue.app/"
        with ZipFile(source) as original:
            names = original.namelist()
            require(len(names) == len(set(names)), "发现同名文件。")
            require(all((n == "Payload/" or n.startswith(root)) and ".." not in PurePosixPath(n).parts
                        and "\\" not in n for n in names), "IPA 内部目录异常。")
            info = plistlib.loads(original.read(root + "Info.plist"))
            require(info["CFBundleIdentifier"] == "com.taoxue.study", "应用标识不一致。")
            executable = root + info["CFBundleExecutable"]
            require(original.getinfo(executable).external_attr >> 16 & 0o111, "可执行文件缺少执行权限。")
            with original.open(executable) as f:
                require(struct.unpack("<II", f.read(8)) == (0xFEEDFACF, 0x0100000C), "需要 arm64 真机程序。")
            with ZipFile(ipa, "x", allowZip64=False) as result:
                for entry in original.infolist():
                    # Seekable ZIP32 output with sizes in each local header. No trailing data descriptor.
                    item = ZipInfo(entry.filename, entry.date_time)
                    item.external_attr = entry.external_attr
                    item.create_system = 3
                    item.create_version = 20
                    item.extract_version = 10
                    with original.open(entry) as src, result.open(item, "w") as dst:
                        shutil.copyfileobj(src, dst, 1024 * 1024)
            with ZipFile(ipa) as packed:
                require(packed.namelist() == names and not packed.testzip(), "IPA 目录或校验失败。")
                for entry in packed.infolist():
                    require(entry.compress_type == ZIP_STORED and not (entry.flag_bits & 9), entry.filename)
                    require(packed.read(entry) == original.read(entry.filename), "包内文件不一致。")
        with ZipFile(wrapper, "x", ZIP_DEFLATED, compresslevel=7, allowZip64=False) as archive:
            archive.write(ipa, target.name)
        with ZipFile(wrapper) as archive:
            require(archive.namelist() == [target.name] and archive.read(target.name) == ipa.read_bytes(),
                    "外层 ZIP 内容不一致。")
        ipa.rename(target)
        wrapper.rename(outer)
    print(info["CFBundleIdentifier"], info["CFBundleShortVersionString"], info["CFBundleVersion"])
    for out in (target, outer):
        print(out.name, out.stat().st_size, hashlib.sha256(out.read_bytes()).hexdigest())


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path)
    parser.add_argument("target", type=Path)
    args = parser.parse_args()
    repack(args.source, args.target)
