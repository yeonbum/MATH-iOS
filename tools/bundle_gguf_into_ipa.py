#!/usr/bin/env python3
"""Insert existing Qwen GGUF and mmproj into an *unsigned* MATE iPhone IPA.

Usage:
  python tools/bundle_gguf_into_ipa.py --ipa MATE-unsigned.ipa \
    --model "D:/models/qwen3-vl-4b.gguf" --vision "D:/models/mmproj.gguf" \
    --out MATE-with-models-unsigned.ipa

The original input IPA and original GGUF files are never modified.
The resulting IPA must be signed AFTER this injection (e.g. Sideloadly).
"""
import argparse
import shutil
import sys
import zipfile
from pathlib import Path

LANGUAGE_IN_IPA = "Payload/MATE.app/Models/language.gguf"
VISION_IN_IPA = "Payload/MATE.app/Models/vision.gguf"
LORA_IN_IPA = "Payload/MATE.app/Models/adapter.gguf"
PROMPT_IN_IPA = "Payload/MATE.app/Models/system_prompt.txt"


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--ipa", type=Path, required=True, help="Unsigned MATE iPhone IPA")
    parser.add_argument("--model", type=Path, required=True, help="Existing language GGUF")
    parser.add_argument("--vision", type=Path, required=True, help="Existing mmproj GGUF")
    parser.add_argument("--lora", type=Path, help="Optional trained LoRA GGUF (e.g. B120-lora-f32.gguf)")
    parser.add_argument("--system-prompt", type=Path, help="Optional exact training system_prompt.txt")
    parser.add_argument("--out", type=Path, required=True, help="Output unsigned IPA with models")
    args = parser.parse_args()
    ipa, model, vision, output = [p.expanduser().resolve() for p in (args.ipa, args.model, args.vision, args.out)]
    lora = args.lora.expanduser().resolve() if args.lora else None
    prompt = args.system_prompt.expanduser().resolve() if args.system_prompt else None
    sources = [(model, LANGUAGE_IN_IPA), (vision, VISION_IN_IPA)]
    if lora:
        sources.append((lora, LORA_IN_IPA))
    if prompt:
        sources.append((prompt, PROMPT_IN_IPA))
    for file in [ipa, *[src for src, _ in sources]]:
        if not file.is_file() or file.stat().st_size == 0:
            parser.error(f"File does not exist or is empty: {file}")
    if any(src.suffix.lower() != '.gguf' for src, _ in sources if src != prompt):
        parser.error("Model and LoRA files must be .gguf")
    if prompt and (prompt.suffix.lower() != '.txt' or prompt.stat().st_size > 16384):
        parser.error("system_prompt.txt must be 1-16384 bytes in .txt format")
    if len({ipa, output, *[src for src, _ in sources]}) != 2 + len(sources):
        parser.error("Input IPA, model files, and output must be different paths")
    if not zipfile.is_zipfile(ipa):
        parser.error("Input .ipa is not a ZIP archive")
    with zipfile.ZipFile(ipa, 'r', allowZip64=True) as z:
        names = set(z.namelist())
        if not any(n.startswith('Payload/MATE.app/') for n in names):
            parser.error("Expected Payload/MATE.app/ inside input IPA")
        if any(arc in names for _, arc in sources):
            parser.error("Input IPA already contains target files; use original unsigned IPA")
    output.parent.mkdir(parents=True, exist_ok=True)
    staging = output.with_name(output.name + '.partial')
    if output.exists() or staging.exists():
        parser.error(f"Output or temporary file already exists: {output} / {staging}")
    print('Copying unsigned IPA...')
    try:
        shutil.copyfile(ipa, staging)
        with zipfile.ZipFile(staging, 'a', allowZip64=True) as z:
            for src, archive_name in sources:
                print(f'Adding {src.name}: {src.stat().st_size:,} bytes -> {archive_name}')
                # GGUF is quantized binary. Store it without recompressing and
                # stream from disk; zipfile writes ZIP64 when needed.
                z.write(src, archive_name, compress_type=zipfile.ZIP_STORED)
        with zipfile.ZipFile(staging, 'r', allowZip64=True) as z:
            for src, archive_name in sources:
                info = z.getinfo(archive_name)
                if info.file_size != src.stat().st_size:
                    raise RuntimeError(f"Length mismatch in archive: {archive_name}")
        staging.replace(output)
    except BaseException:
        staging.unlink(missing_ok=True)
        raise
    print(f'OK: {output} ({output.stat().st_size:,} bytes)')
    print('NEXT: Sign this output IPA using the TESTER\'S Apple account, then install on iPhone.')


if __name__ == '__main__':
    try:
        main()
    except (OSError, zipfile.BadZipFile, RuntimeError) as exc:
        print(f'ERROR: {exc}', file=sys.stderr)
        raise SystemExit(1)
