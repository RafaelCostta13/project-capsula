# Proposta de contrato criptográfico v1 · RF002

**Estado para revisão.** A base aprovada prevê MASTER aleatória de 256 bits gerada por CSPRNG, UUID permanente, uma chave de 256 bits por cápsula via HKDF-SHA256, AES-256-GCM para vídeos e mensagens e SHA-256 sobre o objeto cifrado. Cryptography em Python e OpenSSL em Ruby são as bibliotecas de referência. Os formatos, limites e procedimentos a seguir são candidatos à decisão PD-09. Os únicos dados concretos apresentados são fixtures públicas de laboratório.

| Para revisar | Documento |
| --- | --- |
| Entradas permanentes, representação da MASTER e bytes da derivação | [Derivação](KEY_DERIVATION.md) |
| Cabeçalho autenticado, enquadramento, validação e digest | [Envelope](ENCRYPTION_FORMAT.md) |
| Reserva única, concorrência, falhas e restauração | [Nonces](NONCE_MANAGEMENT.md) |
| Seleção histórica e confirmação da chave recuperada | [Versões e recuperação](VERSIONING.md) |
| Entradas, saídas e reprodução independente | [Vetores](TEST_VECTORS.md) |

A API atribui e preserva parâmetros públicos e a identidade esperada de cada objeto. O Key Manager opera desconectado, sem banco, chamadas externas ou telemetria. A MASTER permanece na fronteira offline. Somente uma chave operacional poderá chegar ao cofre da plataforma pelo procedimento que vier a ser aprovado. O vazamento da MASTER afeta potencialmente todas as cápsulas derivadas. Uma chave operacional expõe potencialmente vídeos e mensagens de toda a cápsula. O controle de data depende da plataforma.

**Para decisão.** PD-09 abrange o perfil de UUID e salt, os campos e tamanhos de v1, a seleção de geração, os limites de uso e a autoridade de reserva após restauração. PD-08 abrange representação e custódia do backup físico, transporte, cofre, rotação e resposta a incidentes. Aprovar este relatório como entrega documental não aprova essas opções.

**Referências consultadas.** A derivação usa Extract e Expand da [RFC 5869, §2 e apêndice A](https://www.rfc-editor.org/rfc/rfc5869). Para UUID, a [RFC 9562, §§4 e 5.4](https://www.rfc-editor.org/rfc/rfc9562) substitui a RFC 4122. Para GCM, a referência final consultada é [SP 800-38D](https://csrc.nist.gov/pubs/sp/800/38/d/final), em particular §§5, 7 e 8 e apêndices A–C. A [consulta preliminar da revisão 1](https://csrc.nist.gov/pubs/sp/800/38/d/r1/2prd) trata, entre outros pontos, da retirada de tags inferiores a 96 bits. Propomos 128 bits. Para SHA-256, a [FIPS 180-4, atualização de 2015](https://csrc.nist.gov/pubs/fips/180-4/upd1/final) registra o plano de revisão. Reavaliar as publicações finais na aprovação do perfil.

## Autoridade de nonces em DEV e TEST

O RF021 implementa alocação sequencial durável por identidade efetiva e a
política candidata v1. Os bytes do contrato de envelope e os vetores vigentes
permanecem iguais. A política precisa de homologação de volume, tentativas de
autenticação, risco agregado e recuperação antes de uso operacional.
[Nonces](NONCE_MANAGEMENT.md)

## Execução sintética do envelope v1

Em DEV e TEST o RF022 integra o contrato de bytes v1 à custódia e à
autoridade de nonces. Usa uma Capsule Key por cápsula, uma reserva
confirmada por operação, um envelope de `N + 83` bytes e SHA-256 externo
de todo o envelope. A verificação interna autentica o objeto completo
e descarta o plaintext. A publicação definitiva e os bloqueios de
produção permanecem nas etapas correspondentes. [Integração](CAPSULE_API_INTEGRATION.md)
