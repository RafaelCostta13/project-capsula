# ADR-003 — Abstração de armazenamento S3

**Estado** Implementado no RF003.

Foi adotado o `aws-sdk-s3` 1.247.0 para acessar os storages DEV mantendo o SDK atrás de `Storage::S3Adapter`. O registro exige escolha explícita de primário ou secundário. A resolução tardia usa credenciais e clientes independentes e permite iniciar Rails sem storage. O SDK completo e Active Storage teriam responsabilidades além das operações internas previstas.

A interface oferece gravação, leitura, metadados, existência, conectividade autenticada e integridade SHA-256. O tamanho é limitado a 64 MiB por operação. A verificação calcula o digest incrementalmente e o download privado em arquivo temporário impede o consumidor de receber uma resposta de transporte parcial. O custo é espaço temporário proporcional ao volume de leituras concorrentes.

O adaptador controla tentativas limitadas para leituras e consultas, com timeouts externalizados e uma tentativa por chamada SDK. Escritas transitórias têm resultado incerto e exigem reconciliação pelo chamador. Gravações podem sobrescrever a mesma key. A interface fica restrita às operações de armazenamento e integridade do RF003, com exclusão e replicação comercial reservadas aos requisitos próprios. SigV4 path-style e checksums opcionais `when_required` são configurações DEV para SeaweedFS. Produção mantém decisões de credenciais, fornecedores e proteção de objetos em aberto.

[Interface implementada](../architecture/STORAGE_INTERFACE.md) · [AWS SDK for Ruby](https://docs.aws.amazon.com/sdk-for-ruby/v3/api/Aws/S3/Client.html)
