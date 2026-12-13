# Interface interna de armazenamento

Obtenha um `Storage::Service` com `Storage::Registry.fetch(:primary)` ou `Storage::Registry.fetch(:secondary)`. A configuração valida exclusivamente a identidade selecionada e o cliente S3 usa seu próprio endpoint, região e credenciais. A resolução é feita sob demanda em cada processo. A camada de negócio trabalha com resultados e erros Ruby de `Storage`. `S3Adapter` concentra as chamadas ao SDK, a tradução de erros e a política de tentativas.

| Operação | Entrada e retorno |
| --- | --- |
| `put_object` | `key:`, `body:`, `content_type:` opcional, `expected_size:` opcional. Retorna `ObjectInfo` do objeto gravado. |
| `get_object` | `key:`, `max_bytes:` opcional e bloco obrigatório. Fornece um arquivo binário legível e `ObjectInfo` ao bloco, depois retorna `ObjectInfo`. |
| `head_object` | `key:`. Retorna `ObjectInfo` com tamanho e metadados disponíveis. |
| `object_exists?` | `key:`. Retorna booleano. Um 404 de objeto só vira `false` se a consulta ao bucket também confirmar acesso. |
| `verify_integrity` | `key:`, `expected_sha256:`, `expected_size:` e `max_bytes:` opcionais. Retorna `Integrity` com estado, tamanho e digest calculado. |
| `check_connection` | Sem parâmetros. Retorna `true` se `HeadBucket` autenticado tiver êxito. |
| `delete_temporary_video` | `key:` sob `temporary/videos/`, exclusiva do destino `:temporary_videos` em DEV e TEST. Uma resposta S3 de sucesso confirma a operação. |

`ObjectInfo` contém `key`, `size` em bytes, `content_type`, `etag`, `last_modified` e `version_id`. Os campos dependentes do fornecedor podem ser `nil`. ETag é metadado técnico. `Integrity.status` é `:ok`, `:size_mismatch` ou `:digest_mismatch`. Quando ambos divergem, o tamanho tem prioridade e o digest calculado continua disponível. Informe o digest esperado em 64 caracteres hexadecimais minúsculos, obtido de fonte independente. SHA-256 cobre todos os bytes recebidos em ordem e detecta diferenças de conteúdo.

## Entradas e streaming

Use keys sintéticas de 1 a 1.024 bytes ASCII. Segmentos separados por `/` começam com letra, dígito, sublinhado ou hífen e aceitam também ponto nas posições seguintes. O formato evita caminhos absolutos, segmentos vazios e segmentos de navegação. O chamador deve usar identificadores técnicos sem dados pessoais.

A entrada de escrita pode ser `String`, `File` aberto em modo binário ou `StringIO`. O IO precisa estar legível e no início. O chamador conserva a responsabilidade de manter a fonte estável durante a operação e de fechá-la depois. `Content-Type` aceita tipo e subtipo ASCII sem parâmetros, até 127 bytes. O padrão é `application/octet-stream`.

O limite padrão e máximo por operação é 64 MiB. A escrita aceita zero bytes e usa um único `PutObject`. Passar uma String implica ter seus bytes previamente em memória. Prefira File para objetos grandes. `get_object` grava em arquivo temporário privado, verifica comprimento e só então fornece o arquivo posicionado no início. O serviço fecha e remove o arquivo ao sair do bloco, inclusive em exceções. Use o arquivo dentro do bloco e processe por partes para manter o consumo de memória limitado. Reserve até 64 MiB de disco temporário por leitura concorrente. A verificação SHA-256 calcula o digest incrementalmente durante a transferência, sem criar arquivo temporário. O limite técnico serve ao RF003, sem definir política comercial de vídeo.

## Falhas e tentativas

| Erro em `Storage::Errors` | Condição |
| --- | --- |
| `ConfigurationError`, `InvalidInputError` | Configuração ou entrada rejeitada antes da operação. |
| `AuthenticationError`, `AccessDeniedError` | Rejeição autenticada identificável ou acesso recusado. O código 403 sem corpo pode representar ambas as causas. |
| `ObjectNotFoundError`, `BucketUnavailableError` | Objeto ausente com bucket acessível ou bucket indisponível/ausente. |
| `ConnectionError`, `TimeoutError`, `StorageUnavailableError` | Comunicação, prazo excedido ou falha transitória do fornecedor, respectivamente. |
| `IncompleteReadError`, `SizeLimitError` | Leitura incompleta ou acima do limite local. |
| `OperationOutcomeUnknownError` | Escrita sem confirmação, potencialmente persistida. |
| `UnexpectedStorageError` | Erro S3 sem classificação específica. |

Timeouts padrão de abertura e leitura são 3 e 30 segundos. A leitura do SDK limita a espera por dados no socket. Uma transferência que progride pode durar mais que esse valor. Cada `HeadBucket` também tem prazo de parede igual à soma dos dois timeouts. O adaptador executa até três tentativas para falhas transitórias em leitura e consulta, incluindo a inicial. O backoff começa em 50 ms e dobra a cada espera. Reiniciar uma leitura reinicia o arquivo ou digest desde o primeiro byte. O SDK recebe uma tentativa por chamada. Erros permanentes e limites locais encerram a operação imediatamente. A consulta adicional ao bucket após um 404 tem orçamento próprio.

Uma escrita tem tentativa única, pode substituir uma key existente e retorna erro de resultado incerto se a resposta se perder ou houver falha transitória. Cabe ao chamador reconciliar o estado antes de uma eventual repetição. O RF015 usa `Storage::Registry.fetch(:temporary_videos)`, com identidade e bucket próprios no primário interno. A API remove chaves de envios compensados e de versões substituídas, estritamente nesse destino. [Operação DEV](../operations/STORAGE_DEV.md#vídeos-temporários-rf015)

O SDK DEV usa SigV4 path-style e checksums opcionais no modo `when_required`. A comparação SHA-256 é independente do provedor. Para endpoints externos configurados no futuro, exige-se HTTPS com validação de certificados. A camada oferece integridade de bytes. Autorização e autenticação de envelopes cifrados pertencem às camadas futuras.

## Exemplo sintético

```ruby
storage = Storage::Registry.fetch(:primary)
key = "rf003/example.bin"
data = "\x00\x80\xFF".b
storage.put_object(key: key, body: data, expected_size: data.bytesize)
storage.head_object(key: key).size
storage.get_object(key: key, max_bytes: 3) { |io, _info| io.read(3) }
storage.verify_integrity(key: key, expected_sha256: Digest::SHA256.hexdigest(data)).status
```

O RF016 usa `Storage::Registry.fetch(:video_validation)` com identidade DEV/TEST somente de leitura no bucket temporário primário. A leitura suporta o argumento interno `directory:` para gravar a cópia de trabalho em diretório privado criado pelo chamador. [Operação DEV](../operations/STORAGE_DEV.md#validação-técnica-de-vídeos-rf016)
