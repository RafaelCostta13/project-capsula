# Referências para a futura Capsule API

O perfil v1 é a referência de desenvolvimento verificada entre Python e Ruby.
O contrato existente rege a codificação e as validações. A entrada em produção
depende das decisões operacionais do Projeto Cápsula.
[Contrato v1](CRYPTOGRAPHIC_CONTRACT.md) · [ADR-001](../adr/ADR-001-perfil-criptografico-de-desenvolvimento.md)

## Parâmetros e associação histórica

1. Ao criar uma cápsula, a API atribui um UUID v4 canônico e gera 32 bytes de
   salt independentes por CSPRNG. Associa ambiente, Master ID, versão
   criptográfica e geração ao registro da chave. O Master ID referencia a
   MASTER correspondente no ambiente offline.
2. Preserve a associação original entre ambiente, UUID e geração, incluindo
   Master ID, salt e versão criptográfica. A combinação histórica deve
   reproduzir os mesmos 32 bytes de Capsule Key com a MASTER correspondente.
   Master ID, ambiente e geração identificam a seleção. A receita HKDF-SHA256
   v1 usa a MASTER binária, o salt original e o contexto
   `b"capsule/key" + b"\x01" + UUID.bytes`.
   [Derivação](KEY_DERIVATION.md) · [Versionamento](VERSIONING.md)
3. O JSON RF008 transfere exclusivamente parâmetros públicos. Contém
   `format_version`, `environment`, `master_id`, `capsule_uuid`, `salt`,
   `crypto_version` e `key_generation`. A API deve produzir o esquema v1
   fechado e tratar versões não reconhecidas como erro.
   [Formato JSON](CAPSULE_PARAMETERS_FORMAT.md)
4. Somente a chave operacional pode ser disponibilizada à plataforma pelo
   procedimento aprovado. A representação canônica é de 64 caracteres
   hexadecimais minúsculos, preservando zeros iniciais, para 32 bytes.
   Valide a associação da Capsule Key com ambiente, cápsula e geração.
   A MASTER permanece offline e jamais deve ser cadastrada na API. O JSON
   RF008 também exclui a Capsule Key. Transporte, cadastro e política de
   cofre dependem de PD-08. [Preparação offline](../operations/CAPSULE_KEY_PROVISIONING.md)

## Envelope e autenticação

Use a especificação do envelope v1 para serializar o AAD de 55 bytes em
ordem binária, usar AES-256-GCM com nonce de 12 bytes e tag integral de 16
bytes e calcular o SHA-256 sobre todo o envelope. Preserve a referência
independente com a identidade esperada do objeto, versões, geração e
digest. Libere conteúdo somente após validar identidade, formato, digest
e tag e conferir a autorização. [Envelope e construção do AAD](ENCRYPTION_FORMAT.md) · [Validação](CRYPTO_VALIDATION.md)

A futura plataforma responde pela unicidade do nonce por chave em todas
as operações, incluindo vídeos, mensagens, concorrência, novas tentativas
e restaurações. A estratégia, os limites por chave e as condições para
retomar escritas após restauração dependem de PD-09 e precisam estar
definidos antes de criptografar em produção. A recuperação de desastre
permanece em PD-21. [Gestão de nonces](NONCE_MANAGEMENT.md) · [Pendências](../project/PENDING_DECISIONS.md)

## Testes exigidos da integração

- Comparar HKDF, bytes dos UUIDs e representação hexadecimal com RFC 5869,
  RF002 e RF010. Conferir zero inicial, determinismo e recuperação com os
  parâmetros originais.
- Conferir o JSON RF008 e a associação histórica. Rejeitar tipos, campos,
  versões, ambiente ou geração incompatíveis. Verificar que a MASTER nunca
  entra no fluxo de provisionamento ou nos registros da plataforma.
- Exercitar AES-GCM nas duas direções entre Python e Ruby com vetores
  oficiais. Comparar AAD, envelope, digest, tag e o conteúdo autenticado.
  Rejeitar chave incorreta, objeto trocado, digest incorreto, adulteração
  de AAD, nonce, ciphertext ou tag, e truncamento. Conferir que nenhuma
  falha libera conteúdo parcial.
- Conferir o caminho de recuperação que começa com a transcrição RF007
  offline e termina na autenticação de objeto histórico. Preservar os
  quatro arquivos de fixtures e a compatibilidade ao evoluir o sistema.
- Após aprovação de PD-09, testar reservas de nonce sob concorrência,
  falhas, retries e restauração. Verificar rejeição de reutilização e
  aplicação dos limites escolhidos antes de permitir novas escritas.

[Vetores oficiais e casos cruzados](PYTHON_RUBY_INTEROPERABILITY.md) · [Vetores RF002](TEST_VECTORS.md) · [Backup físico RF007](MASTER_BACKUP_FORMAT.md)
