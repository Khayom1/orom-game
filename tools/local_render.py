#!/usr/bin/env python3
"""Local software renderer for visual inspection only, never phone performance."""
import os
import hashlib
from pathlib import Path
import shutil
import socket
import secrets
import subprocess
import sys
import tempfile
import time

ROOT=Path(__file__).resolve().parents[1]
# Official4.6.3 Linux x86_64 member, independently verified against the release
# archive. A version banner alone did not detect a corrupted shared executable.
ENGINE_SHA256='f64d4ed19fc9df9440321653fcc80df8c6e365ba7b6de0a29e2cfa9fa71bfeb3'

def verify_engine(engine):
    location=shutil.which(engine)
    if location is None:
        raise RuntimeError('Godot executable is unavailable: '+engine)
    location=Path(location).resolve()
    with location.open('rb') as stream:
        actual=hashlib.file_digest(stream,'sha256').hexdigest()
    if actual!=ENGINE_SHA256:
        raise RuntimeError('Godot executable integrity failed; this render is not accepted evidence. Expected '+ENGINE_SHA256+', got '+actual)
    return str(location),actual
CONFIG='''Section "ServerFlags"
 Option "AutoAddDevices" "false"
 Option "DontVTSwitch" "true"
EndSection
Section "Device"
 Identifier "Dummy"
 Driver "dummy"
 VideoRam 256000
EndSection
Section "Monitor"
 Identifier "Monitor"
 HorizSync 5.0 - 1000.0
 VertRefresh 5.0 - 200.0
 Modeline "1280x720" 74.25 1280 1390 1430 1650 720 725 730 750
EndSection
Section "Screen"
 Identifier "Screen"
 Device "Dummy"
 Monitor "Monitor"
 DefaultDepth 24
 SubSection "Display"
  Depth 24
  Modes "1280x720"
 EndSubSection
EndSection
'''

def main():
    engine=os.environ.get('OROM_GODOT','godot')
    engine,digest=verify_engine(engine)
    print('OROM_LOCAL_ENGINE_BEFORE sha256='+digest,flush=True)
    version=subprocess.check_output([engine,'--version'],text=True,timeout=15).strip()
    if not version.startswith('4.6.3.stable.'):
        raise RuntimeError('OROM render evidence requires Godot 4.6.3; set OROM_GODOT to that executable. Found: '+version)
    display=200+secrets.randbelow(1800)
    with tempfile.TemporaryDirectory(prefix='orom-render-') as directory:
        directory=Path(directory)
        config=directory/'xorg.conf';config.write_text(CONFIG)
        with (directory/'server.log').open('w') as log:
            server=subprocess.Popen(['Xorg',':'+str(display),'-noreset','-ac','-nolisten','unix','-nolisten','local','-listen','tcp','-logfile',str(directory/'xorg.log'),'-config',str(config)],stdout=log,stderr=log)
            try:
                for _ in range(60):
                    if server.poll() is not None:
                        raise RuntimeError((directory/'server.log').read_text())
                    try:
                        with socket.create_connection(('127.0.0.1',6000+display),.2): break
                    except OSError: time.sleep(.1)
                env=os.environ.copy();env['DISPLAY']='127.0.0.1:'+str(display);env['LIBGL_ALWAYS_SOFTWARE']='1'
                args=sys.argv[1:] or ['--','--visual-test']
                method=os.environ.get('OROM_RENDER_METHOD','gl_compatibility')
                if method not in {'gl_compatibility','mobile'}: raise RuntimeError('Unsupported local inspection renderer')
                driver='opengl3' if method=='gl_compatibility' else 'vulkan'
                result=subprocess.run([engine,'--path',str(ROOT),'--rendering-method',method,'--rendering-driver',driver,'--audio-driver','Dummy','--resolution','1280x720',*args],env=env,timeout=min(600,max(30,int(os.environ.get("OROM_RENDER_TIMEOUT","180")))))
                return result.returncode
            finally:
                server.terminate();server.wait(timeout=5)
                # Reject a binary that changed while the process was running,
                # even if the renderer exited0 and saved plausible screenshots.
                _,digest=verify_engine(engine)
                print('OROM_LOCAL_ENGINE_AFTER sha256='+digest,flush=True)

if __name__=='__main__':
    raise SystemExit(main())
