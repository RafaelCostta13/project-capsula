# Execução sintética de criptografia em DEV e TEST

`worker-crypto` é um processo Rails de execução única. O comando padrão exige
um roteiro explícito. O perfil dispõe de redes internas do PostgreSQL
primário, da autoridade do RF021 e do storage temporário. As montagens de
custódia continuam somente leitura e os core dumps estão desabilitados.

1. Use um projeto Compose descartável com `compose.yaml`,
   `compose.dev.yaml`, `compose.admin-dev.yaml`, `compose.custody-dev.yaml`,
   `compose.nonces-dev.yaml` e `compose.crypto-dev.yaml`. Use bancos,
   storages, senhas e segredos sintéticos independentes em DEV e TEST.
2. Defina `CAPSULE_CRYPTO_MASTER_ID=rf022-synthetic-v1` na administração
   de DEV e configure as credenciais RF020/RF021. Configure
   `CRYPTO_DB_PASSWORD`, `STORAGE_VIDEO_ENCRYPTION_ACCESS_KEY_ID` e
   `STORAGE_VIDEO_ENCRYPTION_SECRET_ACCESS_KEY` com valores independentes.
   Execute o bootstrap primário e reaplique os grants pelo serviço de
   migração. Prepare o bucket temporário conforme o RF015. A identidade
   S3 autoriza HEAD/GET nos prefixos de originais e processados.
3. Exporte os parâmetros RF019, derive a chave sintética externamente e
   provisione pela custódia RF020. Ative a autoridade RF021 e inicialize
   a associação. Use um depósito sintético de cápsula publicada e uma
   revisão de vídeo aprovada pelo RF018. [Custódia DEV](CAPSULE_KEY_PROVISIONING.md) · [Autoridade DEV](NONCE_AUTHORITY_DEV.md) · [Storage DEV](STORAGE_DEV.md)
4. Execute a tentativa com `docker compose ... run --rm --no-deps -T
   worker-crypto bin/rails runner <roteiro-sintético>`. O exemplo em
   `tests/crypto/rf022_journey.rb` recebe por stdin as referências públicas
   da fixture. Os arquivos de interoperabilidade desse roteiro devem
   residir em diretório isolado e descartável. O núcleo descarta o envelope
   ao sair do bloco de consumo e mantém a origem RF018.
5. Em manutenção, suspenda as reservas na autoridade, encerre os processos
   de cifra antigos e reconcilie o checkpoint antes de reabrir em nova época.
   Uma falha após a reserva implica outro nonce para qualquer tentativa de
   cifra. Uma transferência futura pode repetir os mesmos bytes de um
   envelope completo. [RF021](NONCE_AUTHORITY_DEV.md)

A autorização do RF022 vale apenas para a jornada sintética. O uso comercial
depende de confirmação independente da chave, de orçamento homologado,
da continuidade física da autoridade, da exclusão de escritores obsoletos
e das condições de preservação e selagem. O SHA-256 externo prova a
integridade dos bytes em relação à referência confiável. A tag AES-GCM
autentica o conteúdo sob a chave e a identidade esperadas.
