#!/usr/bin/env python3
"""Run external actual Game cross-process lease tests in a new disposable XDG.
Never touch a real player save; kill only the test-owned child after its marker.
"""
from __future__ import annotations
import argparse, os, subprocess, time
from pathlib import Path


def main() -> None:
    parser=argparse.ArgumentParser()
    parser.add_argument('--godot',required=True,type=Path)
    parser.add_argument('--project',required=True,type=Path)
    parser.add_argument('--output',required=True,type=Path)
    opt=parser.parse_args()
    out=opt.output.resolve();out.mkdir(parents=True,exist_ok=False)
    xdg=out/'data';xdg.mkdir()
    env={**os.environ,'XDG_DATA_HOME':str(xdg)}
    logs=out/'logs';logs.mkdir()
    project=opt.project.resolve()
    base=[str(opt.godot.resolve()),'--headless','--path',str(project),'--script','res://tests/save_lease_process.gd','--']
    def start(phase:str):
        log=logs/(phase+'.log');stream=log.open('wb')
        child=subprocess.Popen(base+[phase,'--legacy-immediate-qa'],env=env,cwd=project,stdout=stream,stderr=subprocess.STDOUT)
        stream.close();return child,log
    def verify(child,log,timeout=60):
        code=child.wait(timeout=timeout);text=log.read_text(errors='replace')
        if code or 'SCRIPT ERROR:' in text or 'FAIL ' in text or 'LEASE PROCESS FAILURES=0' not in text:raise RuntimeError(f'{log.name}: {code}\n{text[-4000:]}')
        print(log.name+': PASS',flush=True)
    def wait_marker(name:str,child,timeout=60)->Path:
        until=time.monotonic()+timeout
        while time.monotonic()<until:
            matches=list(xdg.rglob(name))
            if len(matches)==1:return matches[0]
            if child.poll() is not None:raise RuntimeError(f'child exited waiting {name}')
            time.sleep(.05)
        raise TimeoutError(name)
    # Concurrent same-slot writable hosts; the peer cannot alter original.
    host,hostlog=start('host')
    try:
        marker=wait_marker('host.ready',host);peer,peerlog=start('peer');verify(peer,peerlog);verify(host,hostlog)
    finally:
        if host.poll() is None:host.kill();host.wait()
    v,vl=start('verify');verify(v,vl)
    # Kill exactly the spawned isolated native test process after durable journal.
    crash,cl=start('crash')
    try:wait_marker('crash.ready',crash)
    finally:
        if crash.poll() is None:crash.kill();crash.wait()
    print('crash.log: expected test-only child stopped after journal marker',flush=True)
    v,vl=start('crash-resume');verify(v,vl)
    save=marker.parent/'rubezh_v4.save';baseline=save.read_bytes()
    if not baseline:raise RuntimeError('missing isolated baseline')
    for phase in ('tamper-sync','tamper-async'):
        # Only the disposable test copy is edited; prior real baseline kept.
        save.write_bytes(baseline)
        for name in ('tamper.ready','tamper.done'):
            p=marker.parent/name
            if p.exists():p.unlink()
        child,log=start(phase)
        try:
            barrier=wait_marker('tamper.ready',child)
            stamp=save.stat();offset=min(128,stamp.st_size-1)
            with save.open('r+b') as f:
                f.seek(offset);value=f.read(1);f.seek(offset);f.write(bytes([value[0]^1]));f.flush();os.fsync(f.fileno())
            os.utime(save,ns=(stamp.st_atime_ns,stamp.st_mtime_ns))
            (barrier.parent/'tamper.done').write_text('isolated external edit complete')
            verify(child,log)
        finally:
            if child.poll() is None:child.kill();child.wait()
    print('ACTUAL MULTIPROCESS SAVE LEASE PASS',flush=True)

if __name__=='__main__':main()
