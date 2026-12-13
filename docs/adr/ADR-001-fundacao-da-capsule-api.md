# ADR-001 — Fundação da Capsule API

**Estado** Implementado no RF001.

A Capsule API segue o monólito modular Rails API Only e usa REST/JSON versionado em `/api/v1`. Ruby 3.4.13 e Rails 8.1.4.1 fornecem uma base estável compatível. Somente os componentes Rails necessários à API, persistência e jobs são ativados. PostgreSQL 17.12 armazena a fila Solid Queue 1.7.2 no mesmo banco lógico da aplicação em cada ambiente, reduzindo o provisionamento inicial. O Puma 8.2.0 recebe HTTP em processo independente dos consumidores.

Docker Compose reproduz a topologia DEV com a mesma imagem para HTTP e jobs, credenciais externas, volume para o banco e processos Rails sem privilégio. Réplicas compartilham PostgreSQL e podem ser escaladas de modo independente. A preparação de banco é uma operação explícita. Compartilhar o banco concentra o consumo de conexões e a indisponibilidade de persistência em uma instância. A operação deve considerar pools, rollout e tempo de encerramento.

O RF001 estabelece a fundação DEV e de testes. As decisões abertas do projeto continuam sob a governança dos documentos oficiais.
