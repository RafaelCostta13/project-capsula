# ADR-013 — Custódia operacional em DEV e TEST

O RF020 usa o mesmo monólito Rails em um perfil privado `custody`, com
credencial PostgreSQL `capsule_custody` e duas montagens somente leitura.
O processo administrativo emite a prova de senha e TOTP vinculada à
cápsula e lê a projeção de estado. A API pública e os workers ficam fora
dos grants e das montagens.

AES-256-KWP pelo OpenSSL protege a Capsule Key e sua associação histórica.
O PostgreSQL garante unicidade pela associação e pelo HMAC da chave efetiva.
Um advisory lock transacional por associação coordena repetições e réplicas.
Um registro de continuidade imutável, inicializado explicitamente pelo papel
estrutural, protege o cofre contra substituição acidental dos arquivos.
O ID identifica a versão configurada e a continuidade verifica os bytes
indiretamente por HMACs separados.

O provisionamento, o consumo da prova e a auditoria são atômicos. O estado
`provisioned_unconfirmed` aguarda determinação independente da origem.
O uso operacional, rotação e liberação em STAGING/PROD exigem decisões
próprias. [Formato e continuidade](../crypto/CAPSULE_KEY_CUSTODY.md)
