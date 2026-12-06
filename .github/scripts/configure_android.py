"""Ajusta o projeto Android gerado pelo `flutter create` para publicação:
- applicationId definitivo da loja
- assinatura de release com a chave de envio (se os secrets existirem)
"""
import os
import re
import sys

APP_ID = "br.com.tropicotelecom.xtreamplayerfree"
path = "android/app/build.gradle.kts"
if not os.path.exists(path):
    sys.exit(f"{path} não encontrado (o Flutter mudou o formato do projeto?)")

s = open(path, encoding="utf-8").read()

s, n = re.subn(r'applicationId\s*=\s*"[^"]*"', f'applicationId = "{APP_ID}"', s)
if n != 1:
    sys.exit("não achei o applicationId para trocar")

if os.environ.get("ANDROID_KEYSTORE_PATH"):
    signing = '''
    signingConfigs {
        create("release") {
            storeFile = file(System.getenv("ANDROID_KEYSTORE_PATH"))
            storePassword = System.getenv("ANDROID_KEYSTORE_PASSWORD")
            keyAlias = System.getenv("ANDROID_KEY_ALIAS")
            keyPassword = System.getenv("ANDROID_KEY_PASSWORD")
        }
    }

    buildTypes {'''
    s, n = re.subn(r"\n\s*buildTypes\s*\{", signing, s, count=1)
    if n != 1:
        sys.exit("não achei o bloco buildTypes")
    s, n = re.subn(r'signingConfig\s*=\s*signingConfigs\.getByName\("debug"\)',
                   'signingConfig = signingConfigs.getByName("release")', s)
    if n != 1:
        sys.exit("não achei a assinatura debug do release")
    print("Assinatura de release configurada.")
else:
    print("Sem chave de envio: APKs saem com assinatura de teste e o AAB não é gerado.")

open(path, "w", encoding="utf-8").write(s)
print("applicationId:", APP_ID)
