# 시험용 가짜 애플 인증서 사슬 (구현사항 215 §10). AppleReceiptVerifierTest가 root.der를 뿌리로 믿고 쓴다.
# 진짜 애플 키가 아니다. 다시 만들기: python3 make_chain.py (openssl 3)
import subprocess, os, tempfile
out = os.path.dirname(os.path.abspath(__file__))
os.makedirs(out, exist_ok=True)
tmp = tempfile.mkdtemp()
def run(*a):
    subprocess.run(a, check=True, cwd=tmp, capture_output=True)
ext = """
[root]
basicConstraints=critical,CA:true
keyUsage=critical,keyCertSign,cRLSign
subjectKeyIdentifier=hash
[inter]
basicConstraints=critical,CA:true,pathlen:0
keyUsage=critical,keyCertSign,cRLSign
subjectKeyIdentifier=hash
authorityKeyIdentifier=keyid
1.2.840.113635.100.6.2.1=ASN1:NULL
[leaf]
basicConstraints=critical,CA:false
keyUsage=critical,digitalSignature
subjectKeyIdentifier=hash
authorityKeyIdentifier=keyid
1.2.840.113635.100.6.11.1=ASN1:NULL
[leafnooid]
basicConstraints=critical,CA:false
keyUsage=critical,digitalSignature
authorityKeyIdentifier=keyid
"""
open(os.path.join(tmp, "ext.cnf"), "w").write(ext)
def key(n):
    run("openssl", "ecparam", "-name", "prime256v1", "-genkey", "-noout", "-out", n + ".key")
def selfsign(n, cn):
    key(n)
    run("openssl", "req", "-new", "-key", n + ".key", "-subj", "/CN=" + cn, "-out", n + ".csr")
    run("openssl", "x509", "-req", "-in", n + ".csr", "-signkey", n + ".key", "-days", "7300", "-sha256",
        "-extfile", "ext.cnf", "-extensions", "root", "-out", n + ".pem")
def sign(n, cn, ca, section):
    key(n)
    run("openssl", "req", "-new", "-key", n + ".key", "-subj", "/CN=" + cn, "-out", n + ".csr")
    run("openssl", "x509", "-req", "-in", n + ".csr", "-CA", ca + ".pem", "-CAkey", ca + ".key", "-CAcreateserial",
        "-days", "7000", "-sha256", "-extfile", "ext.cnf", "-extensions", section, "-out", n + ".pem")
selfsign("root", "Test Root CA G3")
sign("inter", "Test WWDR", "root", "inter")
sign("leaf", "Test StoreKit Leaf", "inter", "leaf")
sign("leafnooid", "Test Leaf No OID", "inter", "leafnooid")
selfsign("otherroot", "Other Root")
sign("otherinter", "Other WWDR", "otherroot", "inter")
sign("otherleaf", "Other Leaf", "otherinter", "leaf")
for n in ["root", "inter", "leaf", "leafnooid", "otherroot", "otherinter", "otherleaf"]:
    run("openssl", "x509", "-in", n + ".pem", "-outform", "DER", "-out", os.path.join(out, n + ".der"))
for n in ["leaf", "leafnooid", "otherleaf"]:
    run("openssl", "pkcs8", "-topk8", "-nocrypt", "-in", n + ".key", "-outform", "DER", "-out", os.path.join(out, n + ".key.der"))
print(sorted(os.listdir(out)))
