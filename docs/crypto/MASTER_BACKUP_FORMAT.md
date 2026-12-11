# Formato físico da MASTER · perfil de desenvolvimento v1

O documento registra a MASTER de 32 bytes, o checksum confidencial e quatro campos
públicos obrigatórios. A homologação do perfil e os procedimentos de custódia em
produção são pendentes.

| Campo | Formato |
| --- | --- |
| backup_version | Inteiro nativo 1. É independente das versões de derivação, envelope e aplicativo. |
| master_id | UUID v4 canônico, minúsculo, com hífens e variante RFC. É gerado explicitamente e preservado em cada recuperação. |
| environment | DEV, STAGING ou PROD, exatamente. |
| generated_at | Data original no calendário gregoriano, em dez caracteres ASCII no formato YYYY-MM-DD. |

A apresentação divide 64 dígitos hexadecimais ASCII minúsculos em oito grupos de oito,
com dois grupos por linha. A transcrição aceita os 64 dígitos sem separador ou a
gramática abaixo. Cada uma das sete fronteiras aceita exatamente um separador.
Os separadores podem variar entre as fronteiras. A entrada deve corresponder por
inteiro, sem espaços iniciais, separadores duplos ou quebra de linha final.
Zeros iniciais são preservados. O checksum aceita 16 dígitos no mesmo alfabeto,
ou quatro grupos de quatro separados por um hífen cada.

```text
hex     = [0-9a-f]
grupo   = hex{8}
sep     = espaço ASCII | LF | CRLF
master  = hex{64} | grupo (sep grupo){7}
checksum = hex{16} | hex{4} ("-" hex{4}){3}
```

## Bytes do checksum

| Offset | Tamanho | Valor |
| ---: | ---: | --- |
| 0 | 21 | ASCII capsule/master-backup |
| 21 | 1 | 01 (versão) |
| 22 | 16 | Bytes do UUID em ordem de rede |
| 38 | 1 | 01 para DEV, 02 para STAGING ou 03 para PROD |
| 39 | 10 | ASCII da data canônica |
| 49 | 32 | MASTER binária original |

Os 81 bytes entram diretamente em SHA-256. Os oito primeiros bytes do digest
formam o checksum. A leitura compara os bytes com hmac.compare_digest. O layout
usa apenas os bytes da tabela, sem terminador ou padding. A comparação confirma
consistência do documento e detecta erros acidentais. Um documento substituído
intencionalmente pode trazer um checksum recalculado. A identidade histórica
depende de autenticar um objeto conhecido com a chave derivada pelo RF006.

A fixture pública fixa cada entrada, os bytes canônicos completos, o digest
integral, o checksum e o agrupamento esperado. O teste Python compara com a
fixture e `ruby tests/interop/verify_rf007.rb` confere a montagem independente.
[Vetor sintético](../../tests/fixtures/rf007-backup-v1.json)

Um leitor futuro deve selecionar a receita pela versão do documento e rejeitar
versões desconhecidas. Preservar esta especificação e o vetor para leitura
histórica. A MASTER e o checksum exigem sigilo equivalente ao do documento
físico e devem permanecer fora de relatórios, logs e da plataforma.
