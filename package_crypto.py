import os,sys
from pathlib import Path
from cryptography.hazmat.primitives import hashes,serialization as ser
from cryptography.hazmat.primitives.asymmetric import rsa,padding
from cryptography.hazmat.primitives.ciphers.aead import AESGCM
pad=padding.OAEP(padding.MGF1(hashes.SHA256()),hashes.SHA256(),None)
if sys.argv[1]=='seal':
    pub=ser.load_pem_public_key(Path(sys.argv[2]).read_bytes())
    key,iv=os.urandom(32),os.urandom(12)
    Path(sys.argv[4]).write_bytes(pub.encrypt(key,pad)+iv+AESGCM(key).encrypt(iv,Path(sys.argv[3]).read_bytes(),None))
elif sys.argv[1]=='open':
    private=ser.load_pem_private_key(Path(sys.argv[2]).read_bytes(),None)
    n=private.key_size//8
    data=Path(sys.argv[3]).read_bytes()
    key=private.decrypt(data[:n],pad)
    Path(sys.argv[4]).write_bytes(AESGCM(key).decrypt(data[n:n+12],data[n+12:],None))
elif sys.argv[1]=='keygen':
    private=rsa.generate_private_key(65537,3072)
    with open(sys.argv[2],'xb') as f:
        f.write(private.private_bytes(ser.Encoding.PEM,ser.PrivateFormat.PKCS8,ser.NoEncryption()))
    Path(sys.argv[3]).write_bytes(private.public_key().public_bytes(ser.Encoding.PEM,ser.PublicFormat.SubjectPublicKeyInfo))
