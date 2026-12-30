# Integração criptográfica da Capsule API

O perfil v1 é a referência de desenvolvimento verificada entre Python e Ruby.
O contrato existente rege a codificação e as validações. A entrada em produção
depende das decisões operacionais do Projeto Cápsula.
[Contrato v1](CRYPTOGRAPHIC_CONTRACT.md) · [ADR-001](../adr/ADR-001-perfil-criptografico-de-desenvolvimento.md)

## Parâmetros e associação histórica

O RF019 implementa a criação e preservação dos parâmetros públicos em DEV e TEST.
Configure `CAPSULE_CRYPTO_ENVIRONMENT=DEV` e `CAPSULE_CRYPTO_MASTER_ID` com um
rótulo sintético explícito no processo administrativo. Use um rótulo sintético
próprio no TEST. A mudança de configuração vale para novas associações.

Com uma sessão administrativa com MFA e `capsules.crypto_parameters.read`, consulte
`GET /api/v1/admin/capsules/{id}/crypto/parameters` ou baixe
`GET /api/v1/admin/capsules/{id}/crypto/parameters/export`. Importe o arquivo
`capsule-<uuid>-g1.json` diretamente no Capsule Key Manager offline e selecione a
MASTER sintética correspondente no utilitário. A derivação ocorre no Key Manager.

Para uma cápsula legada de DEV ou TEST, confirme o UUID original e a ausência de
uma associação criptográfica mantida fora da API. Use `POST` no caminho de
consulta com `authorization_token` da prova `capsule_params_backfill` vinculada
ao UUID, sessão com MFA e `capsules.create` e cabeçalhos `Origin` e `X-CSRF-Token`. O cadastro disputa a mesma linha PostgreSQL que a edição e as
operações de depósito. A resposta repetida devolve os parâmetros já persistidos.
O PostgreSQL verifica compromissos comerciais e histórico de parâmetros na
auditoria. [Contrato administrativo](../api/admin.openapi.yaml)

1. Ao criar uma cápsula, a API atribui um UUID v4 canônico e gera 32 bytes de
   salt independentes por CSPRNG. Associa ambiente, Master ID, versão
   criptográfica e geração à identidade histórica da cápsula. O Master ID referencia a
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
   RF008 também exclui a Capsule Key. O RF020 implementa o fluxo privado
   de cadastro em DEV/TEST com AES-256-KWP. A confirmação inicial da origem
   depende de decisão própria, antes de uso operacional. [Preparação offline](../operations/CAPSULE_KEY_PROVISIONING.md)

## Envelope e autenticação

Use a especificação do envelope v1 para serializar o AAD de 55 bytes em
ordem binária, usar AES-256-GCM com nonce de 12 bytes e tag integral de 16
bytes e calcular o SHA-256 sobre todo o envelope. Preserve a referência
independente com a identidade esperada do objeto, versões, geração e
digest. Libere conteúdo somente após validar identidade, formato, digest
e tag e conferir a autorização. [Envelope e construção do AAD](ENCRYPTION_FORMAT.md) · [Validação](CRYPTO_VALIDATION.md)

A plataforma responde pela unicidade do nonce por chave em todas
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

## Produção sintética de envelopes

O RF022 executa manualmente em DEV e TEST pelo perfil `worker-crypto`.
A fronteira recupera a chave em memória pelo RF020 e reserva nonce e
orçamento no RF021, com commit confirmado imediatamente antes da cifra.
Uma Capsule Key atende a cápsula e cada execução AES-GCM consome outro
nonce. A falha descarta o artefato e conserva os débitos confirmados.

`EnvelopeEncryption` recebe os UUIDs da cápsula, depósito, titular e revisão.
Para vídeo, a revisão determina a origem RF018, o tamanho e o SHA-256
esperados. O serviço confere titularidade, estado e aprovação antes de
ler o objeto, valida os bytes em um arquivo privado anônimo e revalida
a revisão antes da reserva e antes da entrega. Para mensagem, o chamador
sintético fornece os bytes, o tamanho e um UUID novo por revisão. Texto
validado como UTF-8 conserva seus bytes. O título público permanece um
campo próprio do depósito.

O consumidor recebe, dentro de um bloco, a identidade com versões e finalidade,
o tamanho `N + 83`, o SHA-256 binário e hexadecimal e um iterador repetível
dos bytes do envelope. Após o bloco, o descritor é fechado. O RF023 consome
esse resultado para registrar a tentativa, o digest e a origem aprovada antes
do PUT primário. A fila transfere os bytes do primário e a confirmação
transacional revalida o vínculo RF018. Mensagens deste fluxo são sintéticas.
A futura selagem deve conferir também a versão da mensagem, as condições de
pagamento e de preservação. [Preservação redundante](../operations/ENCRYPTED_STORAGE_DEV.md)

### RF024 — Verificação periódica e recuperação corretiva

As verificações leem o envelope v1 de modo incremental e comparam tamanho e SHA-256 com o catálogo RF023. O reparo valida o snapshot de ciphertext e o candidato gravado antes de trocar o local selecionado. A operação conserva os bytes originais, inclusive cabeçalho, nonce e tag, e usa a mesma tentativa criptográfica. O perfil de integridade opera sem credenciais de custódia, reserva de nonce ou acesso aos vídeos originais. [Operação RF024](../operations/ENCRYPTED_INTEGRITY_DEV.md)
