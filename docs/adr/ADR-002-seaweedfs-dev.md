# ADR-002 — SeaweedFS no Compose DEV

**Estado** Implementado no RF002.

A decisão aprovada de executar dois storages locais é implementada com duas instâncias SeaweedFS 4.57 em modo `weed mini`, cada uma com volume completo e identidade S3 própria. As instâncias simulam falhas e recuperação independentes. O uso de uma única máquina mantém custo e operação locais, com falha física compartilhada.

A declaração dos storages e a publicação HTTP local ficam no override DEV. A composição base e a imagem Rails podem executar sem a infraestrutura de storage. A rede privada e o encaminhamento exclusivo de S3 deixam master, filer e volume em loopback. A autenticação e as operações são verificadas com cliente SigV4 path-style.

A compatibilidade validada se limita às operações do RF002. Metadados do filer devem acompanhar os volumes durante a recriação. O Rails poderá usar uma abstração que aceite endpoints compatíveis sem incorporar um fornecedor a suas regras de negócio. A seleção de fornecedores reais, backup e políticas de retenção permanecem pendentes.

[Notícia da versão 4.57](https://github.com/seaweedfs/seaweedfs/releases/tag/4.57)
