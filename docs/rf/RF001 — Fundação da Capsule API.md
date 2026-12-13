# RF001 — Fundação da Capsule API

## 1. Identificação

- Projeto: Capsule API
- Repositório: capsule-api
- Requisito: RF001
- Título: Fundação da Capsule API
- Versão inicial: 0.1.0
- Ambiente: DEV

## 2. Objetivo

Estabelecer a fundação técnica da Capsule API, criando uma
aplicação Ruby on Rails API Only, containerizada, documentada,
testável e preparada para evolução incremental.

A arquitetura deverá permitir escalabilidade horizontal
da API e escalabilidade independente dos workers, sem
necessidade de alteração estrutural das regras de negócio.

Não implementar funcionalidades comerciais neste requisito.

## 3. Documentação de referência

Consultar e respeitar os documentos oficiais do Projeto Cápsula:

- PROJECT_SPECIFICATION.md
- ARCHITECTURE.md
- BUSINESS_RULES.md
- SECURITY.md
- ROADMAP.md
- PENDING_DECISIONS.md

Consultar também o AGENTS.md e as skills existentes no
repositório, quando disponíveis.

Não substituir decisões arquiteturais aprovadas.

Não resolver unilateralmente decisões registradas como
pendentes na documentação oficial.

Caso algum documento obrigatório não esteja disponível,
registrar sua ausência no relatório de implementação.

## 4. Stack tecnológica

Utilizar:

- Ruby.
- Ruby on Rails API Only.
- PostgreSQL.
- Puma.
- Solid Queue.
- Docker.
- Docker Compose.
- RSpec.
- RuboCop.
- OpenAPI.
- GitHub Actions.

Selecionar versões estáveis, suportadas e compatíveis
entre si.

Não utilizar versões beta, release candidates ou
dependências experimentais.

Fixar as versões utilizadas nos respectivos arquivos
de configuração e documentar as escolhas realizadas.

Não utilizar inicialmente:

- Redis.
- Sidekiq.
- Kubernetes.
- Microserviços.
- SQLite como banco da aplicação.
- Frontend integrado ao Rails.

## 5. Arquitetura da aplicação

A aplicação deverá seguir os princípios:

- API First.
- REST.
- JSON.
- Monólito modular.
- Separação de responsabilidades.
- Segurança por padrão.
- Escalabilidade horizontal.
- Configuração externalizada.
- Testabilidade.
- Observabilidade.

Utilizar o versionamento de endpoints:

    /api/v1

O versionamento da API deverá ser independente da versão
comercial da aplicação.

Respeitar as convenções nativas do Ruby on Rails.

Não criar abstrações prematuras, frameworks internos
ou estruturas desnecessariamente complexas.

## 6. Inicialização do Ruby on Rails

Criar a aplicação utilizando o modo API Only.

Configurar:

- PostgreSQL como banco de dados.
- Puma como servidor HTTP.
- Active Record.
- Active Job.
- Solid Queue como backend de jobs.
- RSpec como framework de testes.
- RuboCop para análise estática.

Remover ou não instalar componentes voltados exclusivamente
à renderização de interfaces HTML que não sejam necessários.

A aplicação não deverá possuir frontend próprio.

Os futuros sistemas Capsule Web e Capsule Admin serão
aplicações independentes consumidoras da API.

## 7. Ambiente Docker

Criar o ambiente de desenvolvimento utilizando Docker
e Docker Compose.

### 7.1 Serviços iniciais

O ambiente deverá possuir:

#### app

Responsável pela execução da Capsule API.

- Ruby on Rails.
- Puma.
- Comunicação HTTP.
- Conexão com PostgreSQL.
- Enfileiramento de jobs.
- Configuração por variáveis de ambiente.

#### db

Responsável pelo PostgreSQL.

- Volume persistente.
- Health check.
- Credenciais configuráveis.
- Comunicação por rede interna.
- Sem exposição pública por padrão.

#### worker

Responsável pela execução de jobs do Solid Queue.

- Processo independente da API.
- Utilizar a mesma imagem base da aplicação.
- Conexão com PostgreSQL.
- Configuração independente de concorrência.
- Encerramento controlado.

O serviço worker não deverá executar o servidor HTTP.

O serviço app não deverá executar o worker embutido.

### 7.2 Arquivos Docker

Criar ou configurar:

- Dockerfile.
- compose.yaml.
- .dockerignore.
- Scripts auxiliares estritamente necessários.

Utilizar imagens base oficiais ou de origem confiável.

Priorizar imagens enxutas e builds reproduzíveis.

Executar os processos da aplicação com usuário
não privilegiado.

Evitar a execução da aplicação como root.

### 7.3 Redes

Criar redes Docker compatíveis com a separação entre:

- Entrada HTTP da API.
- Comunicação interna com PostgreSQL.
- Comunicação interna dos workers.

O PostgreSQL não deverá publicar sua porta no host
por padrão.

A API de desenvolvimento deverá publicar sua porta
em localhost por padrão.

A segmentação definitiva das fronteiras pública e
administrativa será detalhada em requisito posterior.

### 7.4 Persistência

Utilizar volumes persistentes para os dados do PostgreSQL.

A recriação dos containers não deverá causar perda
dos dados persistidos.

Não armazenar dados persistentes exclusivamente
no sistema de arquivos interno dos containers app
ou worker.

Não implementar storage de vídeos neste requisito.

## 8. Escalabilidade horizontal

A aplicação deverá ser preparada desde sua fundação
para execução de múltiplas instâncias.

### 8.1 API stateless

A API não deverá depender de estado persistente
armazenado exclusivamente:

- Na memória de um processo.
- No sistema de arquivos local de uma instância.
- Em uma sessão exclusiva de determinado servidor.

O futuro mecanismo de autenticação deverá ser compatível
com múltiplas instâncias da API.

Não implementar autenticação neste requisito.

### 8.2 Instâncias da aplicação

A arquitetura deverá permitir que múltiplas instâncias
Rails utilizem:

- A mesma versão da aplicação.
- A mesma configuração lógica de ambiente.
- O mesmo banco de dados.
- Os mesmos serviços compartilhados.

Não utilizar container_name fixo nos serviços que
precisarão ser replicados.

Não utilizar configurações que impeçam a criação de
múltiplas instâncias em redes internas.

A publicação de uma porta fixa no host para DEV poderá
ser mantida como conveniência, desde que seja documentada
a forma de executar réplicas sem conflito de portas.

### 8.3 Workers independentes

O processamento assíncrono deverá ser independente
dos processos HTTP.

A quantidade de workers deverá poder aumentar ou diminuir
sem exigir alterações no código da aplicação.

A concorrência deverá ser configurável.

Preparar o Solid Queue para execução de múltiplos
processos consumidores.

### 8.4 Operações distribuídas

Estabelecer como diretrizes para os requisitos futuros:

- Idempotência de operações críticas.
- Controle de concorrência no banco de dados.
- Restrições de integridade.
- Transações atômicas.
- Coordenação distribuída quando necessária.
- Tratamento seguro de retries.
- Ausência de dependência de afinidade de sessão.
- Migrações compatíveis com implantação gradual.

Não implementar mecanismos distribuídos genéricos
sem uma necessidade funcional concreta.

### 8.5 Conexões com PostgreSQL

Permitir configuração do pool de conexões por ambiente
e por tipo de processo.

Documentar a relação entre:

- Instâncias da API.
- Processos Puma.
- Threads Puma.
- Workers.
- Pool de conexões.
- Limite de conexões do PostgreSQL.

Considerar também as conexões utilizadas pelo Solid Queue.

Não dimensionar a infraestrutura de produção neste RF.

### 8.6 Encerramento controlado

Garantir que os processos app e worker recebam e
tratem corretamente os sinais de encerramento.

Evitar interrupções abruptas durante a parada normal
dos containers.

Documentar o comportamento esperado de graceful shutdown.

### 8.7 Migrações

Não executar migrações automaticamente e de maneira
concorrente em todas as instâncias da aplicação.

Disponibilizar um procedimento explícito para:

- Preparação do banco.
- Execução de migrações.
- Inicialização da infraestrutura.

A execução de migrações deverá ser tratada como
uma operação controlada de implantação.

## 9. PostgreSQL

Configurar o PostgreSQL como banco oficial da aplicação.

Preparar a configuração para:

- Desenvolvimento.
- Testes.
- Staging.
- Produção.

Neste requisito, provisionar somente os ambientes
de desenvolvimento e testes.

Staging e produção deverão possuir configurações
externalizadas, sem infraestrutura real provisionada.

Garantir isolamento entre o banco de desenvolvimento
e o banco de testes.

Configurar:

- Encoding UTF-8.
- Datas e horários em UTC.
- Pool de conexões configurável.
- Credenciais externas ao código.
- Persistência por volume.

Preparar suporte ao uso de UUIDs conforme a documentação
oficial do projeto.

Não criar tabelas comerciais neste requisito.

Tabelas técnicas necessárias ao funcionamento do Rails
e do Solid Queue são permitidas.

Não implementar ainda:

- Backup automático.
- PITR.
- Réplicas PostgreSQL.
- Particionamento.
- Sharding.
- Alta disponibilidade.

Esses recursos serão tratados em requisitos específicos.

## 10. Solid Queue

Configurar o Solid Queue como backend oficial
do Active Job.

Garantir que:

- A API consiga enfileirar jobs.
- O worker consiga consumir jobs.
- A fila seja persistente.
- O processamento seja independente da API.
- A concorrência seja configurável.
- A configuração do banco utilizado pela fila
  esteja documentada.
- As tabelas técnicas sejam criadas por procedimento
  explícito de preparação do banco.

Criar um teste automatizado de integração que demonstre
o enfileiramento e o processamento de um job inofensivo.

Não criar endpoint público para disparo de jobs de teste.

Não implementar jobs comerciais.

## 11. Variáveis de ambiente

Criar:

    .env.example

O arquivo deverá documentar as variáveis necessárias
para execução local.

Contemplar, quando aplicável:

- RAILS_ENV.
- Porta HTTP.
- Configuração do PostgreSQL.
- Credenciais do PostgreSQL.
- Pool de conexões.
- Threads do Puma.
- Processos do Puma.
- Concorrência dos workers.
- Nível de logging.
- Configurações necessárias ao Rails.

Não incluir segredos reais.

Não versionar arquivos .env contendo credenciais.

Não incluir a MASTER criptográfica ou Capsule Keys
em qualquer variável de ambiente, configuração,
fixture ou arquivo de exemplo.

A política de provisionamento e custódia de chaves
será definida em requisito específico.

Garantir que o arquivo .gitignore proteja:

- Arquivos .env reais.
- config/master.key.
- Chaves privadas.
- Credenciais locais.
- Logs.
- Arquivos temporários.
- Artefatos gerados.
- Configurações sensíveis de desenvolvimento.

Preservar os arquivos de exemplo destinados
ao versionamento.

## 12. Health checks

Implementar endpoints de monitoramento compatíveis
com ambientes containerizados e futuros balanceadores.

### 12.1 Liveness

Endpoint:

    GET /api/v1/health/live

Responsável por informar se o processo HTTP
está operacional.

Resposta HTTP 200:

    {
      "status": "ok"
    }

O endpoint não deverá depender do funcionamento
do PostgreSQL.

### 12.2 Readiness

Endpoint:

    GET /api/v1/health/ready

Responsável por informar se a instância está apta
a receber requisições.

Verificar inicialmente a disponibilidade do
PostgreSQL utilizado pela aplicação.

Resposta HTTP 200 quando disponível:

    {
      "status": "ok"
    }

Resposta HTTP 503 quando indisponível:

    {
      "status": "unavailable"
    }

A verificação deverá possuir tempo de execução limitado.

Não expor:

- Credenciais.
- Hostnames internos.
- Endereços privados.
- Stack traces.
- Versões de dependências.
- Informações detalhadas da infraestrutura.
- Mensagens internas do PostgreSQL.

Os futuros serviços poderão possuir verificações
próprias de saúde.

A indisponibilidade de serviços não essenciais não
deverá necessariamente tornar toda a API indisponível.

### 12.3 Health checks Docker

Configurar verificações de saúde adequadas aos
serviços iniciais.

Não considerar um container saudável apenas porque
seu processo foi iniciado.

## 13. Estrutura inicial do projeto

Organizar o projeto respeitando as convenções Rails.

Estrutura de referência:

    capsule-api/
    ├── .agents/
    ├── .github/
    │   └── workflows/
    ├── app/
    │   ├── controllers/
    │   │   └── api/
    │   │       └── v1/
    │   ├── jobs/
    │   ├── models/
    │   └── services/
    ├── bin/
    ├── config/
    ├── db/
    ├── docs/
    │   ├── project/
    │   ├── architecture/
    │   ├── database/
    │   ├── api/
    │   ├── security/
    │   ├── operations/
    │   ├── adr/
    │   └── rf/
    ├── spec/
    │   ├── requests/
    │   ├── jobs/
    │   └── support/
    ├── .dockerignore
    ├── .env.example
    ├── .gitignore
    ├── .rspec
    ├── .rubocop.yml
    ├── .ruby-version
    ├── AGENTS.md
    ├── CHANGELOG.md
    ├── Dockerfile
    ├── Gemfile
    ├── Gemfile.lock
    ├── README.md
    ├── Rakefile
    └── compose.yaml

A estrutura é uma referência inicial.

Preservar diretórios e arquivos adicionais necessários
ao funcionamento nativo do Rails.

Não criar módulos comerciais vazios apenas para
antecipar funcionalidades futuras.

Não sobrescrever documentos, skills ou configurações
existentes sem analisar seu conteúdo.

## 14. Segurança inicial

Aplicar os seguintes princípios:

- Menor privilégio.
- Configuração segura por padrão.
- Isolamento dos serviços internos.
- Ausência de segredos no código.
- Ausência de segredos nos logs.
- Separação entre desenvolvimento e testes.
- Dependências suportadas.
- Mensagens de erro controladas.
- Ausência de dados pessoais reais nos testes.

Não configurar CORS permissivo com origem universal.

A configuração definitiva de CORS será realizada
durante a integração com os frontends independentes.

Não habilitar rotas administrativas públicas.

Não implementar neste requisito:

- Autenticação.
- Autorização.
- JWT.
- Sessões de usuários.
- TOTP.
- Criptografia de vídeos.
- Derivação de chaves.
- Provisionamento de chaves.

## 15. Logging e observabilidade

Configurar o logging utilizando os mecanismos
nativos do Rails.

Preparar os logs para execução em containers.

Os processos deverão emitir logs pelo stdout/stderr,
conforme apropriado.

Garantir identificação das requisições HTTP
por request ID.

Configurar filtragem de parâmetros sensíveis.

Preparar a filtragem para campos como:

- password.
- password_confirmation.
- token.
- authorization.
- secret.
- master_key.
- capsule_key.
- recovery_code.

Não registrar corpos de requisições contendo
informações sensíveis.

Não instalar plataformas externas de monitoramento.

A observabilidade avançada será implementada
em requisito específico.

## 16. Documentação

Toda documentação deverá refletir o estado real
da aplicação.

### 16.1 README.md

Documentar:

- Objetivo da Capsule API.
- Stack tecnológica.
- Versões utilizadas.
- Pré-requisitos.
- Configuração do ambiente.
- Variáveis de ambiente.
- Inicialização dos containers.
- Preparação do banco.
- Execução de migrações.
- Execução de testes.
- Execução do RuboCop.
- Health checks.
- Inicialização dos workers.
- Encerramento dos serviços.
- Solução de problemas básicos.

Os comandos documentados deverão ser testados.

### 16.2 AGENTS.md

Criar ou complementar o AGENTS.md com as diretrizes
de desenvolvimento da Capsule API.

Incluir:

- Respeito à documentação oficial.
- Implementação incremental por RF.
- Não ampliar unilateralmente o escopo.
- Convenções Ruby on Rails.
- Segurança por padrão.
- Escalabilidade horizontal.
- Testes obrigatórios.
- Atualização documental.
- Restrições criptográficas.
- Proteção de credenciais.
- Relatório de implementação.

Preservar instruções previamente existentes.

Quando houver conflito documental, registrar o conflito
e não modificar decisões aprovadas unilateralmente.

### 16.3 Documentação arquitetural

Criar:

    docs/architecture/SCALABILITY.md

Documentar:

- Escalabilidade vertical.
- Escalabilidade horizontal.
- API stateless.
- Replicação da API.
- Workers independentes.
- Configuração externalizada.
- Banco compartilhado.
- Storage compartilhado futuro.
- Balanceamento de carga futuro.
- Pool de conexões.
- Controle de concorrência.
- Idempotência.
- Migrações compatíveis.
- Graceful shutdown.
- Observabilidade.

Registrar que escalabilidade horizontal não implica
automaticamente alta disponibilidade.

Registrar que a capacidade real deverá ser determinada
por testes de desempenho futuros.

Não modificar unilateralmente os documentos oficiais
gerais do Projeto Cápsula.

### 16.4 Documentação do banco de dados

Criar a documentação inicial em:

    docs/database/

Registrar:

- Tecnologia utilizada.
- Configuração lógica.
- Bancos existentes.
- Tabelas técnicas existentes.
- Estratégia de migrations.
- Isolamento dos ambientes.
- Persistência dos dados.
- Restrições arquiteturais.

Não documentar tabelas comerciais inexistentes.

Utilizar a skill de documentação do banco de dados
quando disponível.

### 16.5 Documentação da API

Criar:

    docs/api/openapi.yaml

Documentar os endpoints implementados:

- GET /api/v1/health/live
- GET /api/v1/health/ready

Incluir:

- Versão do contrato.
- Descrição dos endpoints.
- Schemas das respostas.
- Status HTTP.
- Content-Type.
- Respostas de sucesso e indisponibilidade.

Validar a sintaxe e a estrutura OpenAPI.

Não documentar endpoints inexistentes como implementados.

Utilizar a skill de documentação de endpoints
quando disponível.

### 16.6 ADR

Criar um Architecture Decision Record para registrar
a fundação técnica.

Registrar:

- Rails API Only.
- Monólito modular.
- PostgreSQL.
- Solid Queue.
- Docker Compose.
- Processos HTTP e workers independentes.
- Preparação para escalabilidade horizontal.
- Versões selecionadas.
- Justificativas.
- Consequências e limitações.

Não apresentar decisões pendentes como aprovadas.

### 16.7 Changelog

Criar ou atualizar:

    CHANGELOG.md

Utilizar Semantic Versioning.

Registrar a entrega inicial correspondente à versão 0.1.0.

## 17. Testes automatizados

Configurar o RSpec.

Implementar os testes pertinentes às funcionalidades
deste requisito.

Cobrir obrigatoriamente:

### Health checks

- Liveness retorna HTTP 200.
- Liveness não depende do PostgreSQL.
- Readiness retorna HTTP 200 com PostgreSQL disponível.
- Readiness retorna HTTP 503 quando indisponível.
- Respostas possuem formato JSON esperado.
- Respostas de erro não expõem detalhes internos.
- Endpoints utilizam a versão correta da API.

### Banco de dados

- Conectividade com PostgreSQL.
- Isolamento entre desenvolvimento e testes.
- Preparação das tabelas técnicas necessárias.

### Solid Queue

- Enfileiramento de job.
- Processamento pelo worker.
- Persistência da fila durante indisponibilidade do worker.
- Processamento após reinicialização do worker.

### Segurança e configuração

- Ausência de rotas administrativas públicas.
- Configuração de filtragem de parâmetros sensíveis.
- Ausência de endpoints de testes expostos publicamente.

### Escalabilidade

Realizar uma validação técnica em DEV com pelo menos:

- Duas instâncias da API.
- Um banco PostgreSQL compartilhado.
- Dois processos workers.

A validação deverá demonstrar:

- Inicialização simultânea das instâncias.
- Resposta independente dos health checks.
- Comunicação com o mesmo banco.
- Consumo de jobs por workers independentes.
- Ausência de dependência de estado local persistente.
- Ausência de execução concorrente automática de migrations.

Utilizar uma configuração temporária ou override
de desenvolvimento para evitar conflitos de portas.

Não implementar balanceador de carga neste requisito.

Não confundir essa validação com benchmark,
teste de carga ou homologação de alta disponibilidade.

## 18. Qualidade de código

Configurar o RuboCop utilizando convenções
compatíveis com Ruby on Rails.

Executar a análise estática antes de concluir
a implementação.

Não desabilitar verificações globalmente apenas
para eliminar erros de lint.

Não introduzir dependências desnecessárias.

Utilizar:

- Nomes claros.
- Responsabilidades bem definidas.
- Convenções nativas.
- Código simples.
- Tratamento de erros apropriado.

Não realizar otimizações prematuras.

## 19. Integração contínua

Criar workflow inicial do GitHub Actions.

O workflow deverá executar:

- Instalação das dependências.
- Preparação do PostgreSQL de testes.
- Preparação das tabelas técnicas.
- Testes automatizados.
- RuboCop.
- Análise de segurança estática com Brakeman.
- Verificação de dependências Ruby com vulnerabilidades
  conhecidas, utilizando ferramenta compatível.

Utilizar banco e dados exclusivos de testes.

Não utilizar segredos reais.

Não realizar deploy automático.

Não configurar infraestrutura de produção.

Registrar eventuais limitações das verificações
de segurança utilizadas.

## 20. Restrições de escopo

Não implementar neste requisito:

- Cadastro de usuários.
- Autenticação.
- Autorização.
- Contas administrativas.
- Cadastro de cápsulas.
- Depósitos.
- Pagamentos.
- Upload de vídeos.
- FFmpeg.
- Processamento de mídia.
- SeaweedFS.
- Storage S3.
- Criptografia AES-256-GCM.
- HKDF.
- Gerenciamento de nonces.
- Cofre de chaves.
- Notificações.
- Abertura de cápsulas.
- Exclusão de conteúdo.
- Backup automatizado.
- Disaster Recovery.
- Frontend.
- Nginx.
- Cloudflare.
- Balanceador de carga.
- Kubernetes.
- Infraestrutura de staging ou produção.

Não criar implementações provisórias dessas
funcionalidades sem autorização.

## 21. Critérios de aceitação

O RF001 será considerado concluído quando:

- [ ] A aplicação Rails estiver configurada em API Only.
- [ ] O ambiente Docker estiver funcional.
- [ ] O PostgreSQL estiver operacional.
- [ ] Os dados do PostgreSQL persistirem após recriação
      dos containers.
- [ ] O Puma estiver operacional.
- [ ] O Solid Queue estiver configurado.
- [ ] O worker executar independentemente da API.
- [ ] O processamento de jobs estiver validado.
- [ ] Os endpoints de liveness e readiness funcionarem.
- [ ] A API retornar JSON corretamente.
- [ ] O isolamento do banco de testes estiver validado.
- [ ] As configurações estiverem externalizadas.
- [ ] Não existirem segredos reais versionados.
- [ ] A replicação básica da API estiver validada.
- [ ] A execução de múltiplos workers estiver validada.
- [ ] As migrações possuírem procedimento controlado.
- [ ] O encerramento dos processos estiver validado.
- [ ] Os testes automatizados estiverem aprovados.
- [ ] O RuboCop estiver aprovado.
- [ ] As verificações iniciais de segurança estiverem
      executadas.
- [ ] O workflow de CI estiver configurado.
- [ ] A documentação OpenAPI estiver atualizada.
- [ ] A documentação do banco estiver atualizada.
- [ ] O SCALABILITY.md estiver criado.
- [ ] O AGENTS.md estiver criado ou atualizado.
- [ ] O README.md estiver atualizado.
- [ ] O CHANGELOG.md estiver atualizado.
- [ ] Nenhuma funcionalidade fora do escopo tiver sido
      implementada.

## 22. Relatório de implementação

Ao finalizar, criar:

    docs/rf/RF001.md

O relatório deverá conter:

1. Resumo da implementação.
2. Versões das tecnologias utilizadas.
3. Arquivos criados.
4. Arquivos modificados.
5. Dependências adicionadas.
6. Serviços Docker configurados.
7. Configurações do PostgreSQL.
8. Configurações do Solid Queue.
9. Endpoints implementados.
10. Testes executados.
11. Resultado quantitativo dos testes.
12. Resultado do RuboCop.
13. Resultado das verificações de segurança.
14. Resultado da validação com múltiplas instâncias.
15. Limitações identificadas.
16. Testes não executados e justificativas.
17. Decisões técnicas tomadas.
18. Documentação atualizada.
19. Pendências e conflitos documentais.
20. Checklist dos critérios de aceitação.

Não declarar como aprovado um teste que não foi executado.

Não ocultar falhas, limitações ou bloqueios.

Não iniciar automaticamente o RF002.

## 23. Resultado esperado

Ao concluir este requisito, a Capsule API deverá possuir
uma fundação técnica funcional, segura por padrão,
documentada, testável e preparada para evolução.

A infraestrutura deverá permitir iniciar o desenvolvimento
em uma única máquina e evoluir futuramente para múltiplos
servidores, preservando o monólito modular.

O projeto deverá estar pronto para receber os próximos
requisitos sem introduzir dependências desnecessárias
ou comprometer as decisões arquiteturais aprovadas.