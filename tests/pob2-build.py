"""PoB build XML (from tests/pob2-build.lua) to a build code: zlib, base64url."""
import base64, sys, zlib
xml = open(sys.argv[1], "rb").read()
print(base64.urlsafe_b64encode(zlib.compress(xml, 9)).decode())
