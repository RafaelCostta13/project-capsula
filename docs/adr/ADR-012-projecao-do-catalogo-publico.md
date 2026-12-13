# ADR-012 — Projeção e capas do catálogo público

O armazenamento e a entrega de capas descritos neste ADR registram a fase original. A manutenção posterior adotou volumes dedicados e distribuição estática. [Operação atual](../operations/CATALOG_DEV.md)

**Estado** Implementado em DEV/test no RF013.

A API pública consulta `public.public_capsules`. A view pertence ao migrador, usa verificação de acesso às tabelas pelo proprietário e habilita `security_barrier`. A associação interna limita o acesso aos registros `published` e `suspended` cuja capa vigente esteja marcada `attached`. A view com JOIN não é atualizável. O papel `capsule_public` recebe apenas SELECT nessa projeção e nenhum acesso direto às tabelas administrativas de cápsulas e capas. [PostgreSQL 17 CREATE VIEW](https://www.postgresql.org/docs/17/sql-createview.html)

A listagem e o detalhe enviam campos explícitos de apresentação. Para a imagem, a API resolve o objeto pela projeção, verifica tipo, limite, tamanho e SHA-256 e reconsulta a associação antes de enviar o WebP. A identidade S3 envia pedidos só ao primário de capas, com `Read:capsule-dev-covers`. As identidades de objetos e de escrita de capas continuam separadas. A listagem e o detalhe consultam apenas PostgreSQL e permanecem disponíveis quando a imagem está indisponível. [Credenciais SeaweedFS](https://github.com/seaweedfs/seaweedfs/wiki/S3-Credentials)

O servidor envia `Cache-Control: no-store` nos metadados, imagens e erros. Uma consulta nova observa a visibilidade e a capa vigentes no PostgreSQL. O conteúdo que já chegou a um visitante pode permanecer com ele. A janela civil é calculada separadamente do estado e a disponibilidade comercial permanece falsa. A compra futura deverá reavaliar sua própria elegibilidade. [Operação do catálogo](../operations/CATALOG_DEV.md)
