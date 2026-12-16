#!/usr/bin/env python3
"""Actual POSIX create-only reservation in deliberately disposable test roots."""
from __future__ import annotations

import hashlib
import os
import re
import secrets
import stat
from dataclasses import dataclass
from pathlib import Path

LOCK = ".lr103-exclusive-solo-owner"
MARKER = ".lr103-synthetic-root"
DEFAULT = "OROM-world-v2.save"
SLOTS = {"default": DEFAULT, **{f"{i:02d}": f"OROM-world-v2-slot-{i:02d}.save" for i in range(1,9)}}
SIDECARS = {"orom-life.cfg", "orom-life.cfg.tmp", "OROM-village.json", "OROM-village.json.tmp"}
MAX_FIXTURE_FILE = 262_144


class Hold(RuntimeError):
    pass


def need(x, why):
    if not x:
        raise Hold(why)


@dataclass(frozen=True)
class Lease:
    slot: str
    intent: str
    token: str
    root: tuple[int,int]
    directory: tuple[int,int]


def identity(s):
    return s.st_dev,s.st_ino


def open_absolute_without_links(path: Path) -> int:
    need(path.is_absolute() and path == Path(os.path.abspath(path)), "canonical_fixture_root_only")
    current=os.open("/",os.O_RDONLY|os.O_DIRECTORY|os.O_NOFOLLOW|os.O_CLOEXEC)
    try:
        for component in path.parts[1:]:
            next_fd=os.open(component,os.O_RDONLY|os.O_DIRECTORY|os.O_NOFOLLOW|os.O_CLOEXEC,dir_fd=current)
            os.close(current);current=next_fd
        return current
    except OSError:
        os.close(current)
        raise Hold("insecure_or_renamed_fixture_root") from None


class FixtureAuthority:
    """No component in the acceptance candidate calls this against a real game."""
    def __init__(self, root: Path, nonce: str):
        need(root.name.startswith("orom-lr103-fixture-") and re.fullmatch("[0-9a-f]{32}",nonce) is not None,
             "fixture_root_only")
        self.path=root
        self.fd=open_absolute_without_links(root)
        self.nonce=nonce
        self.io=[]
        self.token=None
        self.lockfd=None
        self.root=identity(os.fstat(self.fd))
        try:
            fs=os.fstat(self.fd)
            need(fs.st_uid==os.geteuid() and stat.S_IMODE(fs.st_mode)&0o077==0,"insecure_fixture_root_mode")
            self.marker=identity(os.stat(MARKER,dir_fd=self.fd,follow_symlinks=False))
            need(self._bounded_regular(self.fd,MARKER,64)==nonce.encode(),"fixture_marker_mismatch")
        except BaseException:
            os.close(self.fd)
            raise

    @staticmethod
    def _bounded_regular(parent: int, name: str, length: int) -> bytes:
        # lstat first to avoid opening a FIFO/block device even in scratch.
        before=os.stat(name,dir_fd=parent,follow_symlinks=False)
        need(stat.S_ISREG(before.st_mode) and before.st_nlink==1 and 0<before.st_size<=length,"unsupported_fixture_path")
        fd=os.open(name,os.O_RDONLY|os.O_NOFOLLOW|os.O_NONBLOCK|os.O_CLOEXEC,dir_fd=parent)
        try:
            opened=os.fstat(fd)
            need(stat.S_ISREG(opened.st_mode) and opened.st_nlink==1 and identity(opened)==identity(before)
                 and opened.st_size==before.st_size and opened.st_mtime_ns==before.st_mtime_ns
                 and opened.st_ctime_ns==before.st_ctime_ns,"fixture_path_changed")
            result=bytearray()
            while len(result)<=length:
                chunk=os.read(fd,min(4096,length+1-len(result)))
                if not chunk:
                    break
                result.extend(chunk)
            after=os.fstat(fd)
            named=os.stat(name,dir_fd=parent,follow_symlinks=False)
            need(identity(after)==identity(opened)==identity(named) and after.st_nlink==named.st_nlink==1
                 and after.st_size==opened.st_size and after.st_mtime_ns==opened.st_mtime_ns and
                 after.st_ctime_ns==opened.st_ctime_ns and len(result)==opened.st_size,"fixture_content_changed")
            return bytes(result)
        finally:
            os.close(fd)

    def _named_root_still_exact(self) -> bool:
        try:
            reopened=open_absolute_without_links(self.path)
            try:
                now=os.fstat(reopened)
                if identity(now)!=self.root or now.st_uid!=os.geteuid() or stat.S_IMODE(now.st_mode)&0o077:
                    return False
                marker=os.stat(MARKER,dir_fd=reopened,follow_symlinks=False)
                return identity(marker)==self.marker and self._bounded_regular(reopened,MARKER,64)==self.nonce.encode()
            finally:
                os.close(reopened)
        except (OSError,Hold):
            return False

    def reserve(self, slot: str, intent: str, role: str) -> Lease:
        need(self.token is None and role=="offline" and intent in ("new","continue") and slot in SLOTS and
             (intent!="new" or slot!="default"),"fixture_reservation_scope")
        need(self._named_root_still_exact(),"stale_named_fixture_root")
        try:
            os.mkdir(LOCK,0o700,dir_fd=self.fd)  # atomic; never steal an existing lease
        except FileExistsError:
            raise Hold("already_reserved_no_steal") from None
        lock=os.open(LOCK,os.O_RDONLY|os.O_DIRECTORY|os.O_NOFOLLOW|os.O_CLOEXEC,dir_fd=self.fd)
        self.lockfd=lock
        lease=Lease(slot,intent,secrets.token_hex(16),self.root,identity(os.fstat(lock)))
        fd=os.open("claim",os.O_WRONLY|os.O_CREAT|os.O_EXCL|os.O_NOFOLLOW|os.O_CLOEXEC,0o600,dir_fd=lock)
        try:
            os.write(fd,lease.token.encode())
            os.fsync(fd)
        finally:
            os.close(fd)
        os.fsync(lock)
        self.token=lease
        need(self.same(lease),"named_fixture_root_changed_during_reserve")
        return lease

    def same(self, lease: Lease) -> bool:
        if type(lease) is not Lease or lease!=self.token or self.lockfd is None or not self._named_root_still_exact():
            return False
        try:
            named=os.stat(LOCK,dir_fd=self.fd,follow_symlinks=False)
            return stat.S_ISDIR(named.st_mode) and identity(named)==lease.directory==identity(os.fstat(self.lockfd)) and (
                lease.root==identity(os.fstat(self.fd)) and self._bounded_regular(self.lockfd,"claim",64)==lease.token.encode())
        except (OSError,Hold):
            return False

    def probe(self, lease: Lease, *, primary: str="", expected_digest: str="") -> dict:
        need(self.same(lease),"stale_fixture_owner")
        self.io.append("metadata")
        names=os.listdir(self.fd)
        base=SLOTS[lease.slot]
        selected={base,base+".bak",base+".tmp",base+".rejected"}
        if lease.slot=="default":
            selected|=SIDECARS
        rel_prefix=base.casefold()+".relationships-v1-"
        considered=selected|{name for name in names if name.casefold().startswith(rel_prefix)}
        folded={item.casefold() for item in considered}
        for name in names:
            if name.casefold() in folded:
                need(name in considered and (not name.casefold().startswith(rel_prefix) or name.startswith(base+".relationships-v1-")),
                     "alias_fixture_path")
                record=os.stat(name,dir_fd=self.fd,follow_symlinks=False)
                need(stat.S_ISREG(record.st_mode) and record.st_nlink==1,"unsupported_reserved_fixture_path")
        if lease.intent=="new":
            need(not considered.intersection(names) and not primary and not expected_digest,"selected_new_slot_occupied")
            need(self.same(lease),"named_fixture_root_changed_during_probe")
            return {"classification":"empty", "selected":None, "sha256":None, "unchanged":True}
        need(primary in {base,base+".bak"} and re.fullmatch("[0-9a-f]{64}",expected_digest) is not None and primary in names,
             "existing_checkpoint_needs_bound_native_witness")
        self.io.append("checkpoint")
        raw=self._bounded_regular(self.fd,primary,MAX_FIXTURE_FILE)
        need(hashlib.sha256(raw).hexdigest()==expected_digest and self.same(lease),"fixture_checkpoint_changed")
        return {"classification":"checkpoint","selected":primary,"sha256":expected_digest,
                "standalone_evidence":sorted(SIDECARS.intersection(names)) if lease.slot=="default" else []}

    def create_playtest_only(self, lease: Lease, marker: bytes, *, authorized_pair: bool) -> str:
        need(lease.intent=="new" and authorized_pair is True and self.same(lease),"fixture_write_without_pair")
        need(self.probe(lease)["classification"]=="empty","fixture_new_claim_no_longer_empty")
        basename=SLOTS[lease.slot]
        out=os.open(basename,os.O_WRONLY|os.O_CREAT|os.O_EXCL|os.O_NOFOLLOW|os.O_CLOEXEC,0o600,dir_fd=self.fd)
        try:
            os.write(out,marker)
            os.fsync(out)
        finally:
            os.close(out)
        self.io.append("authorized_create")
        return basename

    def release(self, lease: Lease) -> None:
        need(self.same(lease),"no_foreign_reservation_cleanup")
        os.unlink("claim",dir_fd=self.lockfd)
        # Still own the exact named directory in the trusted fixture root.
        need(identity(os.stat(LOCK,dir_fd=self.fd,follow_symlinks=False))==lease.directory,"refuse_replaced_lock_name")
        os.rmdir(LOCK,dir_fd=self.fd)
        os.close(self.lockfd)
        self.lockfd=None
        self.token=None

    def close(self) -> None:
        if self.lockfd is not None:
            os.close(self.lockfd)
            self.lockfd=None
        os.close(self.fd)
