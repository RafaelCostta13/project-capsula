# Custódia das Capsule Keys

O RF020 implementa custódia manual em DEV/TEST. Cada cápsula tem uma única
Capsule Key de 32 bytes. O Capsule Key Manager deriva a chave por HKDF-SHA256
v1 a partir da MASTER offline e dos parâmetros históricos RF019. A KEK de 32
bytes é independente da MASTER e serve exclusivamente ao encapsulamento. O
segredo de identidade, também de 32 bytes, é independente de ambos.
[Derivação](KEY_DERIVATION.md) · [Parâmetros históricos](CAPSULE_PARAMETERS_FORMAT.md)

## Formato interno CPKW v1

Ruby/OpenSSL chama o OpenSSL com `id-aes256-wrap-pad` (AES-256-KWP).
O KWP protege o registro inteiro, sem AAD externo. Os campos são concatenados
na ordem abaixo. Os inteiros usam big-endian sem sinal. [RFC 5649](https://www.rfc-editor.org/rfc/rfc5649.html) · [NIST SP 800-38F](https://doi.org/10.6028/NIST.SP.800-38F)

| Campo | Bytes | Codificação |
| --- | ---: | --- |
| Magic | 4 | ASCII `CPKW` |
| Versão | 1 | `1` |
| Ambiente | 1 | DEV `1`, STAGING `2`, PROD `3` |
| UUID da cápsula | 16 | UUID v4 canônico em bytes |
| Salt | 32 | Salt original |
| Crypto version | 4 | `1` |
| Key generation | 4 | `1` |
| Comprimento do Master ID | 2 | Entre 1 e 256 bytes |
| Master ID | 1–256 | UTF-8 original, preservando espaços e composição Unicode |
| Capsule Key | 32 | Valor binário |

O conteúdo tem 97–352 bytes. O ciphertext tem 112–360 bytes em múltiplos
de 8. Após o unwrap autenticado, o serviço compara o comprimento e todo o
prefixo com a codificação canônica derivada da associação RF019 esperada.
Valida a identidade HMAC antes de entregar os 32 bytes ao bloco interno
autorizado por meio de um objeto com acesso explícito via `with_bytes`. A
representação para inspeção e serialização exclui os bytes. O serviço fica
restrito ao perfil de custódia DEV/TEST e limpa sua cópia ao sair do bloco.

## Continuidade e unicidade

A identidade persistida usa HMAC-SHA256 com o segredo de identidade e a
mensagem `ASCII("capsule/key-identity/v1") || 0x00 || Capsule Key`. O
índice único impõe unicidade no banco. Ambientes e bancos isolados com
segredos independentes têm índices distintos. Use MASTERs independentes.

A inicialização explícita grava uma única linha imutável de continuidade.
Ela vincula o KEK ID à KEK e ao ambiente Rails por um HMAC sobre
`"capsule/kek-continuity/v1" || 0x00 || Rails.env || 0x00 || kek_id`.
Um segundo HMAC, com o segredo de identidade, usa
`"capsule/identity-continuity/v1" || 0x00 || Rails.env`. A operação recusa
uma configuração ausente ou divergente. A futura rotação da KEK deve
preservar o segredo de identidade e reconciliar a configuração do cofre.

## Confirmação inicial

Wrap, unwrap e correspondência histórica verificam a recuperabilidade dos
bytes informados. A confirmação independente da derivação pela MASTER correta
permanece pendente. O estado `provisioned_unconfirmed` bloqueia o uso
operacional da chave. A confirmação de cápsulas novas e a recuperação de
históricas seguem procedimentos distintos. O Key Manager permanece offline
e a plataforma responde pelos futuros nonces e pelo orçamento por chave.
[Recuperação histórica](KEY_RECOVERY.md) · [Operação DEV](../operations/CAPSULE_KEY_PROVISIONING.md)
