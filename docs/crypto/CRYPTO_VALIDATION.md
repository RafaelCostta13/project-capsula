# Confirmação de uma Capsule Key com um objeto conhecido

A validação offline requer a chave operacional candidata, o envelope completo, a identidade esperada do objeto, o SHA-256 esperado e o limite em bytes para esta operação. O chamador deve obter a identidade e o digest de um registro histórico confiável, independente do envelope recebido. Copiar a identidade do próprio cabeçalho permitiria substituir o objeto solicitado por outro autêntico.

| Interface em `capsule_key_manager.core` | Resultado |
| --- | --- |
| `crypto_envelope.ObjectIdentity(envelope_version, crypto_version, key_generation, capsule_uuid, deposit_uuid, object_uuid, content_type)` | Registro imutável da identidade. As versões, geração e finalidade são inteiros nativos. Os UUIDs são strings v4 canônicas, minúsculas e com hífens. |
| `crypto_envelope.build_expected_aad(expected_identity)` | Valida os sete campos e retorna os 55 bytes de AAD em ordem de rede. |
| `crypto_envelope.parse_envelope(envelope, *, max_envelope_size)` | Interpreta o objeto binário e retorna identidade, AAD, nonce, uma visão de leitura do ciphertext e tag. A interpretação é estrutural. |
| `crypto_validation.validate_envelope_integrity(envelope, expected_sha256)` | Compara o hash de todos os bytes com a referência binária de 32 bytes. Útil isoladamente para verificar corrupção de um objeto já limitado pelo chamador. |
| `crypto_validation.validate_capsule_key_against_envelope(capsule_key, envelope, expected_identity, expected_sha256, *, max_envelope_size)` | Retorna None somente após confirmar a chave pela autenticação do objeto esperado. |

## Sequência de validação

1. Conferir tipos e limite explícito do envelope completo. O limite precisa ser inteiro e comportar os 83 bytes mínimos. Quem lê um arquivo deve impor o limite **antes** de carregá-lo. O módulo recebe bytes já alocados em memória e trabalha em uma única operação, sem streaming.
2. Validar a estrutura da chave com o RF004. Uma chave de 32 bytes passa nessa etapa independentemente de sua origem.
3. Interpretar o cabeçalho e aceitar apenas envelope v1, derivação v1, geração 1, UUIDs v4 da variante RFC e finalidade 1 (vídeo) ou 2 (mensagem). O cabeçalho ocupa 55 bytes, seguido de nonce de 12, ciphertext de comprimento variável e tag integral de 16. Um objeto de 83 bytes admite conteúdo vazio. [Formato do envelope](ENCRYPTION_FORMAT.md)
4. Reconstruir o AAD a partir da identidade esperada e exigir igualdade byte a byte. Conferir SHA-256 do envelope completo contra o digest externo. Essa comparação detecta corrupção, mas qualquer pessoa que substitua objeto e digest pode recalcular o hash.
5. Autenticar com AESGCM.decrypt usando a Capsule Key, o nonce, o ciphertext seguido da tag e o AAD esperado. Descartar imediatamente o retorno da biblioteca. O sucesso confirma a correspondência da chave para aquele objeto. Os outros objetos da cápsula exigem verificações próprias.

## Erros, sigilo e limites

Tipos inválidos geram TypeError. Limite, estrutura, UUID ou finalidade inválidos, perfil desconhecido, identidade divergente, falha de integridade e falha de autenticação geram ValueError com mensagens fixas por motivo. InvalidTag indica falha na combinação de chave, nonce, AAD, ciphertext e tag. Esse resultado sozinho não identifica qual entrada está incorreta. Falha interna do backend gera RuntimeError. Os erros públicos da cifra omitem a exceção original.

O núcleo não publica, persiste ou devolve o plaintext ou a chave. A autenticação por Cryptography pode alocar temporariamente o plaintext inteiro, além dos buffers internos. Descartar a referência não garante apagar a memória do Python, swap ou dumps. Dimensionar o limite local considerando esse custo. O limite local não define o tamanho comercial de um vídeo nem um orçamento de uso da chave.

A referência de interoperabilidade é o envelope sintético reproduzido em Ruby/OpenSSL. O teste de integração deriva a chave com o RF004 e autentica o mesmo objeto com o RF005. A homologação de produção, o fluxo completo de recuperação e os controles de custódia, transporte, nonces e restauração continuam pendentes. [Vetores de referência](TEST_VECTORS.md)

## Verificação interna Rails

`EnvelopeVerification.authenticate` opera pelo perfil sintético RF022 e
recebe um descritor legível e reposicionável, uma identidade esperada,
o tamanho exato e o SHA-256 binário externo. A recuperação usa os
parâmetros históricos dessa identidade. O verificador confere tamanho,
AAD v1, SHA-256, nonce e tag e descarta os bytes intermediários em
memória. O resultado é somente o SHA-256 do plaintext autenticado para
comparação de fixtures. A verificação preserva o estado
`provisioned_unconfirmed`. [RT-042](../project/TECHNICAL_REVIEW_BACKLOG.md)
