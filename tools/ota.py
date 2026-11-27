#!/usr/bin/env python3
"""Install the signed app over Wi-Fi or Tailscale: package an .ipa, write an itms-services page, serve it.

iOS only installs from HTTPS with a trusted certificate. Put a TLS proxy in front of the local port,
e.g. `tailscale serve --bg --https=8443 http://127.0.0.1:8099`, and pass that public URL as --url.
POST /upload stores a device log in build/ota/logs (used by builds with FACTORIO_LOG_UPLOAD_URL).
"""
import argparse
import html
import http.server
import plistlib
import subprocess
import tempfile
import time
from pathlib import Path
from config import ROOT

SIGNED = ROOT/'build/Xcode/Build/Products/Debug-iphoneos/FactorioProbe.app'

def package(app, out, url):
    out.mkdir(parents=True, exist_ok=True)
    info = plistlib.loads((app/'Info.plist').read_bytes())
    if not (app/'embedded.mobileprovision').exists():
        raise SystemExit(f'{app} is not development-signed; build it with Xcode/xcodebuild first.')
    with tempfile.TemporaryDirectory(dir=ROOT/'build') as stage:
        payload = Path(stage)/'Payload'
        payload.mkdir()
        subprocess.run(['ditto', str(app), str(payload/app.name)], check=True)
        ipa = out/'FactorioProbe.ipa'
        ipa.unlink(missing_ok=True)
        subprocess.run(['ditto', '-c', '-k', '--sequesterRsrc', '--keepParent', str(payload), str(ipa)], check=True)
    manifest = dict(items=[dict(
        assets=[dict(kind='software-package', url=f'{url}/FactorioProbe.ipa')],
        metadata={'bundle-identifier': info['CFBundleIdentifier'], 'bundle-version': info['CFBundleVersion'],
                  'kind': 'software', 'title': info.get('CFBundleDisplayName', 'Factorio')})])
    (out/'manifest.plist').write_bytes(plistlib.dumps(manifest))
    link = html.escape(f'itms-services://?action=download-manifest&url={url}/manifest.plist')
    size = ipa.stat().st_size/1e9
    (out/'index.html').write_text(f'<!doctype html><meta name="viewport" content="width=device-width">'
        f'<body style="font:20px -apple-system;padding:40px"><p><a href="{link}">Install Factorio ({size:.1f} GB)</a></p>'
        f'<p>Build {html.escape(info["CFBundleVersion"])}. Keep the network connected until the icon finishes loading.</p></body>\n')
    print(f'Packaged {ipa} ({size:.1f} GB)', flush=True)

def serve(out, port):
    class Handler(http.server.SimpleHTTPRequestHandler):
        def __init__(self, *a, **k): super().__init__(*a, directory=str(out), **k)
        def do_POST(self):
            if self.path != '/upload': return self.send_error(404)
            size = int(self.headers.get('Content-Length', 0))
            if size > 64 << 20: return self.send_error(413)
            (out/'logs').mkdir(exist_ok=True)
            (out/'logs'/f'{time.strftime("%Y%m%d-%H%M%S")}.log').write_bytes(self.rfile.read(size))
            self.send_response(204); self.end_headers()
    print(f'Serving {out} on http://127.0.0.1:{port} (Ctrl-C to stop)', flush=True)
    http.server.ThreadingHTTPServer(('127.0.0.1', port), Handler).serve_forever()

def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument('--url', required=True, help='Public HTTPS base URL, e.g. https://mymac.tailnet.ts.net:8443')
    parser.add_argument('--app', type=Path, default=SIGNED)
    parser.add_argument('--port', type=int, default=8099)
    parser.add_argument('--no-package', action='store_true', help='Serve the existing package')
    parser.add_argument('--no-serve', action='store_true')
    args = parser.parse_args()
    if not args.url.startswith('https://'):
        parser.error('--url must be https://; iOS refuses over-the-air installs over plain HTTP')
    out = ROOT/'build/ota'
    if not args.no_package: package(args.app, out, args.url.rstrip('/'))
    if not args.no_serve: serve(out, args.port)

if __name__ == '__main__':
    main()
