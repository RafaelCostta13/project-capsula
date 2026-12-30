# Changelog

## [Não publicado]

- RF026. Sessão administrativa com inatividade padrão de 30 minutos e máximo absoluto de oito horas. A consulta de sessão usa cota própria de 60 por minuto por identidade no PostgreSQL.
- Provas de senha e TOTP para criação, edição, capas, transições e cadastro legado de parâmetros. OpenAPI administrativo 1.16.0.

## [0.24.0] — 2026-12-14

- Agendamento limitado de HEAD e SHA-256 integral de envelopes preservados. Saúde de réplicas, incidentes e indicadores operacionais.
- Recuperação corretiva em ambos os sentidos com nova localização, verificação do mesmo ciphertext e histórico de candidatos.
- Perfil segregado `worker-integrity` e consultas administrativas privadas com MFA e `storage.integrity.read`.
- OpenAPI administrativo 1.15.0 e público 1.11.0. Disponibilidade comercial desabilitada.

## [0.23.0] — 2026-12-14

- Catálogo PostgreSQL de envelopes, réplicas e candidatos de transferência, com digest imutável e confirmação vinculada à revisão aprovada.
- Preservação de uma cifra em dois SeaweedFS privados, com SHA-256 integral, replicação Solid Queue e reconciliação de gravações incertas.
- Perfil `worker-storage` dedicado em DEV e TEST. Disponibilidade comercial desabilitada. OpenAPI público 1.11.0 e administrativo 1.14.0.

## [0.22.0] — 2026-12-14

- Perfil interno `worker-crypto` para ensaios sintéticos com a custódia RF020 e a reserva durável de nonces RF021.
- AES-256-GCM incremental com verificação da revisão aprovada, envelope v1, SHA-256 e verificação interna sem entrega de plaintext.
- Disponibilidade comercial desabilitada. Contratos OpenAPI público 1.11.0 e administrativo 1.14.0.

## [0.21.0] — 2026-12-14

- Autoridade PostgreSQL independente para reservas sequenciais de 96 bits e débito do orçamento por chave efetiva em DEV e TEST.
- Consulta administrativa de capacidade e estado de escrita no OpenAPI administrativo 1.14.0.
- Procedimentos explícitos de inicialização, suspensão e retomada com verificação dos totais históricos.

## [0.20.0] — 2026-12-14

- Provisionamento manual de Capsule Keys em DEV e TEST no perfil privado de custódia, com AES-256-KWP, identidade HMAC única e controle de continuidade da KEK e do segredo de identidade.
- OpenAPI administrativo 1.13.0 com prova vinculada à cápsula, cadastro idempotente e consulta de estado `provisioned_unconfirmed`.
- Grants de custódia segregados, trilha de auditoria e procedimento explícito de geração, instalação e recuperação dos segredos.

## [0.19.0] — 2026-12-14

- RF019 persiste e protege os parâmetros criptográficos históricos no PostgreSQL. A criação administrativa grava cápsula, parâmetros e auditoria em uma transação.
- O contrato administrativo 1.12.0 documenta consulta, exportação RF008 e cadastro explícito de cápsulas legadas em DEV e TEST.

## [0.18.0] — 2026-12-13

- Pré-visualização privada em DEV e TEST com GET, HEAD, Range e If-Range, usando a sessão do titular.
- Identidade imutável por versão de conteúdo com SHA-256. Aprovação explícita, idempotente, revogável e invalidada pela substituição do vídeo.
- Descarte recuperável do original excedente após aprovação do resultado processado. OpenAPI 1.11.0.

## [0.17.0] — 2026-12-13

- Classificação técnica pelo perfil versionado `video-profile-v1-dev` em DEV e TEST, com preservação do MP4 compatível.
- Solicitação, consulta e cancelamento de remux ou transcodificação pelo titular. A fila dedicada usa FFmpeg isolado e valida o resultado com FFprobe antes da confirmação no SeaweedFS.
- Uma referência de processamento por original vigente, com retenção compartilhada e compensação de resultados obsoletos.
- OpenAPI 1.10.0.

## [0.16.0] — 2026-12-12

- Validação técnica assíncrona de MP4, QuickTime e WebM em DEV e TEST com FFprobe 7.1.4, armazenamento temporário primário e fila Solid Queue dedicada.
- Consulta dos estados e metadados técnicos e nova solicitação do titular após interrupção ou falha operacional. OpenAPI 1.9.0.

## [0.15.0] — 2026-12-12

- Recebimento, substituição e consulta privada de metadados de vídeos temporários em DEV e TEST.
- Bucket e credencial dedicados no SeaweedFS primário, limite provisório de 64 MiB e expiração registrada em 24 horas.
- Metadados com um vídeo por depósito no PostgreSQL, confirmação S3 e troca transacional da referência. OpenAPI 1.8.0.

## [0.14.0] — 2026-12-12

- Depósitos individuais em rascunho, com UUID, titular e cápsula permanentes.
- Criação com sessão elegível em DEV e TEST e consulta, listagem e edição de título restritas ao titular.
- Criação coordenada com alterações administrativas e disponibilidade comercial desabilitada. OpenAPI 1.7.0.

## Manutenção das thumbnails

- Capas públicas com URLs por UUID e distribuição estática em Nginx.
- Upload WebP 800 × 800, volumes separados e migração com verificação de cópias legadas.
- Removidos streaming Rails, quotas de imagem e credenciais S3 de capas em execução.

## [0.13.0] — 2026-12-11

- Catálogo anônimo com listagem, detalhe, busca literal, filtros de data e capa vigente.
- View PostgreSQL de leitura, identidade S3 dedicada às capas e cotas por tipo de consulta.
- Janela civil e estado expostos separadamente da disponibilidade comercial, que permanece bloqueada.

## [0.12.0] — 2026-12-11

- Capas administrativas validadas e normalizadas em WebP no primário DEV, com credencial restrita e reconciliação de referências.
- Publicação, suspensão, retomada e retorno a rascunho com provas específicas, concorrência e auditoria. Primeira publicação e moeda preservadas.
- PD-18 consolidada e marcos de homologação definidos. Disponibilidade comercial desabilitada.

## [0.11.0] — 2026-12-11

- Criação, listagem, busca, consulta e edição de cápsulas em rascunho na API administrativa.
- Data civil de abertura, preço inteiro em centavos com moeda BRL explícita e controle otimista de versão.
- Papel de cápsulas por provisionamento, reautenticação para alterações sensíveis, auditoria transacional e grants restritos.

## [0.10.0] — 2026-12-11

- Perfis público e administrativo exclusivos, com redes e credenciais PostgreSQL segregadas.
- Provisionamento operacional, MFA obrigatório e autorização explícita de segurança administrativa.
- Auditoria append-only para papéis operacionais e contrato OpenAPI privado.

## [0.9.0] — 2026-12-11

- MFA opcional de clientes por TOTP no login e retomada cadastral.
- Configuração, substituição, desativação, códigos de recuperação de uso único e avisos simulados.
- Prova TOTP recente para emissão do código pessoal do RF008 e OpenAPI 1.5.0.

## [0.8.0] — 2026-12-11

- Recuperação de senha DEV com dois e-mails verificados ou e-mail verificado e código pessoal de uso único.
- Redefinição atômica com revogação de sessões, avisos simulados e coordenação com login e retomada.
- OpenAPI 1.4.0 e backlog de revisão técnica.

## [0.7.0] — 2026-12-11

- Verificação individual de e-mails e WhatsApp com códigos temporários, limites e entrega simulada via Solid Queue.
- Progresso cadastral e estado `contacts_verified` em sessão restrita, com bloqueio do login normal.
- Persistência de desafios, invalidação na correção de contatos e OpenAPI 1.3.0.

## [0.6.0] — 2026-12-11

- Cadastro DEV de clientes com UUID permanente, autodeclaração, 2 a 5 e-mails e WhatsApp pendentes.
- Sessão restrita para consultar o próprio cadastro, retomar com senha, corrigir contatos pendentes e encerrar a sessão.
- Controle concorrente no PostgreSQL, limites distribuídos de tentativa e documentação OpenAPI 1.2.0.

## [0.5.0] — 2026-12-11

- Login, identificação e logout públicos com BCrypt, sessões PostgreSQL, expiração e revogação.
- Cookies protegidos, CSRF, CORS restrito e limitação compartilhada de tentativas.
- Base persistente separada para autenticação administrativa futura e limpeza técnica de sessões e contadores.

## [0.4.0] — 2026-12-10

- Modelagem inicial de usuários, contatos, administradores e cápsulas com UUID v4 e integridade relacional PostgreSQL.
- Normalização e unicidade de e-mails por domínio, proteção contra exclusão em cascata e data civil de abertura da cápsula.
- Catálogo físico, modelo conceitual, ADR, diagramas e testes de integridade e concorrência.

## [0.3.0] — 2026-12-10

- Interface interna Ruby para criação explícita de buckets DEV, gravação, leitura, metadados, existência, conectividade e verificação SHA-256 sobre S3.
- Clientes AWS SDK independentes, limites configuráveis de comunicação e resultado incerto explícito para escritas sem confirmação.
- Testes unitários e suíte de integração Ruby com ambos os storages, falhas reais e leituras entre réplicas.

## [0.2.0] — 2026-12-10

- Duas instâncias SeaweedFS 4.57 independentes com S3 autenticado, exclusivas do Docker Compose DEV.
- Suíte de infraestrutura para verificar SHA-256, persistência, indisponibilidade e recuperação, com workflow próprio de CI.

## [0.1.0] — 2026-12-10

- Fundação Rails API Only com PostgreSQL, Puma e worker Solid Queue independente no Docker Compose.
- Health checks JSON em `/api/v1`, contrato OpenAPI e preparação controlada do banco.
- Testes RSpec, análise estática, auditoria Ruby e workflow GitHub Actions.
