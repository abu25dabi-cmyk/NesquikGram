"""Verify the actual unsigned iPhone app in the downloaded IPA. No code is run."""
import hashlib
import pathlib
import plistlib
import re
import struct
import sys
import zipfile


def require(condition, reason):
    if not condition:
        raise ValueError(reason)


def check_mach(data, kind):
    require(len(data) >= 32, 'Truncated Mach-O')
    magic, cpu, _, filetype, count, size, _, _ = struct.unpack_from('<8I', data)
    require(magic == 0xfeedfacf and cpu == 0x0100000c, 'Expected thin arm64 Mach-O')
    require(filetype == kind and 32 + size <= len(data), 'Unexpected binary type or size')
    position = 32
    platform = None
    for _ in range(count):
        command, length = struct.unpack_from('<2I', data, position)
        require(length >= 8 and position + length <= 32 + size, 'Invalid load command')
        if command == 0x32:
            require(length >= 24, 'Invalid platform record')
            platform = struct.unpack_from('<I', data, position + 8)[0]
        if command == 0x25:
            platform = 2
        position += length
    require(position == 32 + size and platform == 2, 'Expected iOS device platform, not simulator')


def verify(path):
    with zipfile.ZipFile(path) as archive:
        files = archive.namelist()
        require(len(files) == len(set(files)), 'Duplicate ZIP entries')
        require(not any('..' in pathlib.PurePosixPath(f).parts or '\\' in f or f.startswith('/') for f in files), 'Unsafe ZIP path')
        require(not any(f.endswith(('.mobileprovision', '.p12', '.p8', '/ng-ci.json')) or '/PlugIns/' in f and '.appex/' in f for f in files), 'Signing materials or extensions found')
        require(archive.testzip() is None, 'Invalid archive CRC')
        apps = [f[:-10] for f in files if re.fullmatch(r'Payload/[^/]+\.app/Info\.plist', f)]
        require(len(apps) == 1, 'Expected one iOS application')
        root = apps[0]
        plist = plistlib.loads(archive.read(root + 'Info.plist'))
        require(plist['CFBundleDisplayName'] == 'Nesquik Gram', 'Wrong display name')
        require(plist['CFBundleIdentifier'] == 'org.nesquik.gram', 'Wrong bundle')
        require(plist['CFBundlePackageType'] == 'APPL', 'Wrong package type')
        require('iPhoneOS' in plist['CFBundleSupportedPlatforms'], 'Not an iPhoneOS build')
        require(1 in plist['UIDeviceFamily'], 'Phone family missing')
        check_mach(archive.read(root + plist['CFBundleExecutable']), 2)
        for framework in ('TelegramUIFramework', 'TelegramCoreFramework', 'PostboxFramework', 'MtProtoKitFramework'):
            info = root + 'Frameworks/' + framework + '.framework/'
            library = plistlib.loads(archive.read(info + 'Info.plist'))['CFBundleExecutable']
            data = archive.read(info + library)
            check_mach(data, 6)
            if framework == 'TelegramUIFramework':
                require(b'NesquikGramMod' in data, 'Mod code not linked')
        print(plist['CFBundleDisplayName'], plist['CFBundleShortVersionString'], plist['CFBundleVersion'], plist['MinimumOSVersion'])
    with open(path, 'rb') as binary:
        sha = hashlib.sha256()
        for block in iter(lambda: binary.read(1 << 20), b''):
            sha.update(block)
    print(sha.hexdigest(), pathlib.Path(path).name)


def self_test():
    for cpu, platform, kind, expected in ((0x0100000c, 2, 2, True), (0x0100000c, 7, 2, False),
                                          (0x01000007, 2, 2, False), (0x0100000c, 2, 6, False)):
        header = struct.pack('<14I', 0xfeedfacf, cpu, 0, kind, 1, 24, 0, 0, 0x32, 24, platform, 0, 0, 0)
        try:
            check_mach(header, 2)
            result = True
        except ValueError:
            result = False
        require(result == expected, 'Verifier test failed')
    print('IPA verifier self-test passed')


if __name__ == '__main__':
    if sys.argv[1:] == ['--self-test']:
        self_test()
    elif len(sys.argv) == 2:
        verify(sys.argv[1])
    else:
        raise SystemExit('Pass an IPA path or --self-test')
