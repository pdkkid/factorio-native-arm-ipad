#!/usr/bin/env python3
"""Fetch pinned upstream SDL and compile a separate ARM64 iOS platform library."""
import argparse
import hashlib
import subprocess
import tarfile
import urllib.request
from pathlib import Path
from config import ROOT, CMAKE

# Must match the SDL3 version statically linked into the game (SDL_GetVersion of 2.1.25 = 3004018).
VERSION='3.4.18'
SHA256='c4b08b950bd29d83caae0ab8d884298d27046a9d30700fb42841c50992665c90'
URL=f'https://github.com/libsdl-org/SDL/archive/refs/tags/release-{VERSION}.tar.gz'

def main():
    parser=argparse.ArgumentParser()
    parser.add_argument('--sdk',choices=['iphoneos','iphonesimulator'],default='iphonesimulator')
    args=parser.parse_args()
    (ROOT/'reports').mkdir(exist_ok=True)
    vendor=ROOT/'build/vendor'
    vendor.mkdir(parents=True,exist_ok=True)
    archive=vendor/f'SDL3-{VERSION}.tar.gz'
    if not archive.exists(): urllib.request.urlretrieve(URL,archive)
    if hashlib.sha256(archive.read_bytes()).hexdigest()!=SHA256:
        raise ValueError('SDL archive checksum mismatch')
    source=vendor/f'SDL-release-{VERSION}'
    if not source.exists():
        with tarfile.open(archive) as tar: tar.extractall(vendor,filter='data')
    # Keep the upstream code intact; add only our small input adapter to its
    # existing target, which can then call SDL's private event/state functions.
    with tarfile.open(archive) as tar:
        upstream=tar.extractfile(f'SDL-release-{VERSION}/CMakeLists.txt').read().decode()
    cmake=upstream+'\n# Local iPad input adapter\n'+f'target_sources(SDL3-shared PRIVATE "{ROOT}/probe/SDLInputBridge.c")\n'+f'target_include_directories(SDL3-shared PRIVATE "{source}/src")\n'
    cmake_file=source/'CMakeLists.txt'
    if cmake_file.read_text()!=cmake: cmake_file.write_text(cmake)
    # SDL's iOS 10 orientation workaround reads the deprecated statusBarOrientation, which is wrong
    # in scene-based apps, and swaps the view's width/height whenever the keyboard shows or hides.
    # The UIWindow bounds it starts from are already correct.
    for relative,old,new in [('src/video/uikit/SDL_uikitvideo.m',
            'if (fullscreen && (landscape != (frame.size.width > frame.size.height))) {',
            'if (false && fullscreen && landscape) {')]:
        with tarfile.open(archive) as tar:
            pristine=tar.extractfile(f'SDL-release-{VERSION}/{relative}').read().decode()
        assert pristine.count(old)==1, f'SDL patch no longer applies: {relative}'
        patched=pristine.replace(old,new)
        if (source/relative).read_text()!=patched: (source/relative).write_text(patched)
    build=ROOT/'build'/('sdl-simulator' if args.sdk=='iphonesimulator' else 'sdl-iphoneos')
    with (ROOT/f'reports/sdl-configure-{args.sdk}.log').open('w') as log:
        subprocess.run([CMAKE,'-S',str(source),'-B',str(build),'-DCMAKE_SYSTEM_NAME=iOS',
            '-DCMAKE_OSX_SYSROOT='+args.sdk,'-DCMAKE_OSX_ARCHITECTURES=arm64',
            '-DCMAKE_OSX_DEPLOYMENT_TARGET=26.0','-DSDL_SHARED=ON','-DSDL_STATIC=OFF',
            '-DSDL_TEST_LIBRARY=OFF','-DSDL_TESTS=OFF','-DSDL_EXAMPLES=OFF','-DSDL_INSTALL=OFF','-DCMAKE_BUILD_TYPE=Release'],
            check=True,stdout=log,stderr=subprocess.STDOUT)
    with (ROOT/f'reports/sdl-build-{args.sdk}.log').open('w') as log:
        subprocess.run([CMAKE,'--build',str(build),'-j','8'],check=True,stdout=log,stderr=subprocess.STDOUT)
    print(build/'libSDL3.0.dylib')

if __name__=='__main__': main()
