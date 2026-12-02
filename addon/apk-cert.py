#!/usr/bin/env python3
"""Print the manager-signature values a KernelSU-based kernel checks for an APK.

KernelSU-family kernels (BakaSU, FinaSU, ...) recognise their manager app by
the signing certificate in the APK Signature Scheme v2 block: the first
certificate of the first signer, compared by DER length and SHA-256. This
reads exactly that certificate (mirroring kernel/manager/apk_sign.c) and
prints:

    <size-hex> <sha256-hex>        e.g.  0x033b c371061b...

Usage: apk-cert.py <app.apk> [--make]
  --make  print KSU_EXPECTED_SIZE2/KSU_EXPECTED_HASH2 assignments instead
"""
import hashlib
import struct
import sys

APK_SIG_BLOCK_MAGIC = b"APK Sig Block 42"
V2_BLOCK_ID = 0x7109871A


def fail(msg):
    sys.exit(f"apk-cert: {msg}")


def length_prefixed(buf, off, end):
    """Return (start, stop) of a uint32-length-prefixed field at buf[off:]."""
    if off + 4 > end:
        fail("truncated length prefix")
    (n,) = struct.unpack_from("<I", buf, off)
    start, stop = off + 4, off + 4 + n
    if stop > end:
        fail("length prefix exceeds its container")
    return start, stop


def v2_first_certificate(data):
    # End of central directory (EOCD): last occurrence of its signature.
    eocd = data.rfind(b"PK\x05\x06", max(0, len(data) - 65557))
    if eocd < 0:
        fail("not a zip/APK (no EOCD)")
    (cd_offset,) = struct.unpack_from("<I", data, eocd + 16)

    # APK Signing Block sits right before the central directory:
    # u64 size | pairs... | u64 size | 16-byte magic
    if data[cd_offset - 16:cd_offset] != APK_SIG_BLOCK_MAGIC:
        fail("no APK Signing Block (APK is not signed with scheme v2+)")
    (block_size,) = struct.unpack_from("<Q", data, cd_offset - 24)
    block_start = cd_offset - block_size - 8
    pos, pairs_end = block_start + 8, cd_offset - 24

    v2 = []
    while pos < pairs_end:
        (pair_len,) = struct.unpack_from("<Q", data, pos)
        (pair_id,) = struct.unpack_from("<I", data, pos + 8)
        value_start, pair_end = pos + 12, pos + 8 + pair_len
        if pair_id == V2_BLOCK_ID:
            v2.append((value_start, pair_end))
        pos = pair_end
    if len(v2) != 1:
        fail(f"expected exactly one v2 signature block, found {len(v2)}")

    start, end = v2[0]
    signers_s, signers_e = length_prefixed(data, start, end)        # signers sequence
    signer_s, signer_e = length_prefixed(data, signers_s, signers_e)  # first signer
    sd_s, sd_e = length_prefixed(data, signer_s, signer_e)          # signed data
    _, digests_e = length_prefixed(data, sd_s, sd_e)                # digests sequence
    certs_s, certs_e = length_prefixed(data, digests_e, sd_e)       # certificates sequence
    cert_s, cert_e = length_prefixed(data, certs_s, certs_e)        # first certificate
    return data[cert_s:cert_e]


def main():
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    if len(args) != 1:
        fail(__doc__.strip().splitlines()[-3])
    with open(args[0], "rb") as f:
        cert = v2_first_certificate(f.read())
    size = f"0x{len(cert):04x}"
    digest = hashlib.sha256(cert).hexdigest()
    if "--make" in sys.argv:
        print(f"KSU_EXPECTED_SIZE2 := {size}")
        print(f"KSU_EXPECTED_HASH2 := {digest}")
    else:
        print(size, digest)


if __name__ == "__main__":
    main()
