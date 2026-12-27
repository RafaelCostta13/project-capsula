# AGENTS.md — Capsule API

## Missão e fontes de verdade
Backend Rails API Only do Projeto Cápsula. Trabalhe somente no RF solicitado; não inicie o próximo RF, não crie/troque branches, não faça deploy ou commit sem solicitação. Preserve alterações existentes e não execute comandos destrutivos sem autorização.

Antes de alterar código, leia o RF, este arquivo, `docs/project/PROJECT_SPECIFICATION.md` e as seções pertinentes de `ARCHITECTURE.md`, `BUSINESS_RULES.md`, `SECURITY.md`, `ROADMAP.md` e `PENDING_DECISIONS.md` (todos em `docs/project/`). Consulte ADRs e contratos específicos quando relevantes. Não releia toda a documentação a cada tarefa. Decisões explicitamente aprovadas prevalecem sobre propostas; reporte conflitos e bloqueie apenas a parte afetada. Não ratifique pendências por conta própria.

## Skills locais
Use somente as skills necessárias. Leia o SKILL.md correspondente antes da alteração:
- `.agents/skills/database-documentation/SKILL.md`: migrations, schema, modelos persistentes e banco.
- `.agents/skills/api-documentation/SKILL.md`: rotas, controllers, contratos HTTP e OpenAPI.
- `.agents/skills/crypto-integration/SKILL.md`: chaves, envelopes, nonces, integridade e recuperação.
Skills não autorizam ampliar o RF. Não duplique suas instruções em relatórios.

## Arquitetura e código
- Rails API Only, REST/JSON `/api/v1`, monólito modular, PostgreSQL, Solid Queue, Docker Compose. Sem Redis, Sidekiq, Kubernetes ou microserviços inicialmente.
- Prefira convenções Rails e serviços com responsabilidades concretas; não crie abstrações vazias.
- API stateless; estado durável em serviços compartilhados. Workers independentes do HTTP, mesma base de código; concorrência e pools configuráveis; não depender de afinidade de sessão ou disco local persistente.
- Use transações, constraints e idempotência onde houver concorrência ou retries. Migrações controladas, nunca disparadas por todas as réplicas; planeje compatibilidade durante rollout.
- Preserve isolamento público/privado: rotas administrativas ausentes no processo público; menor privilégio e autorização no servidor. A separação efetiva será implementada nos RFs próprios.
- DEV, STAGING e PROD isolados; dados sintéticos em DEV/STAGING. Sem exposição desnecessária de portas; processos não privilegiados. Configuração externa e graceful shutdown.

## Segurança e preservação
- Nunca aceite MASTER operacional na API nem a coloque em Git, prompts, env, logs ou backups online. Capsule Keys operacionais somente pelo procedimento/cofre aprovado; nunca em texto puro no banco ou logs. Material sintético público das fixtures oficiais é exclusivamente de teste.
- A referência criptográfica v1 em `docs/crypto/` é de desenvolvimento; não homologa produção. Não alterar bytes do contrato sem decisão/versionamento. Nonce único por chave efetiva; bloquear cifra quando não houver prova da unicidade após restauração. PD-08, PD-09 e recuperação de desastre exigem decisão própria.
- Nunca liberar conteúdo parcial antes da autenticação GCM e da autorização do titular, estado e data. Não prometer inviolabilidade absoluta.
- Não apagar conteúdo selado automaticamente, nem permitir abertura antecipada ordinária. Respeite as condições de pagamento e preservação antes do selamento.
- Filtre segredos e dados privados de logs, erros e telemetria; sem CORS universal permissivo. Não exponha objetos privados diretamente.

## Design System e UX

A documentação oficial de design está localizada em `docs/design/`.

Antes de implementar ou modificar interfaces gráficas, consulte
os documentos pertinentes à tarefa:

- docs/design/DESIGN_SYSTEM_CORE.md
- docs/design/DESIGN_SYSTEM.md
- docs/design/DESIGN_TOKENS.json
- docs/design/COMPONENTS.md
- docs/design/UX_WEB.md
- docs/design/UX_ADMIN.md
- docs/design/ACCESSIBILITY.md
- docs/design/MOTION_DESIGN.md

O protótipo aprovado está localizado em `docs/design/prototype/`.

Diretrizes obrigatórias:

- Priorizar Tailwind CSS, Flowbite e Flowbite Icons.
- Reutilizar componentes e padrões existentes.
- Respeitar a identidade visual Digital Ocean.
- Respeitar a regra cromática 60-30-10.
- Não introduzir novos padrões visuais sem justificativa.
- Consultar apenas os documentos pertinentes à tarefa.
- Manter a documentação atualizada quando houver alterações.
- Utilizar o protótipo como referência visual e de navegação,
  não como código de produção.
- Em caso de conflito, respeitar as regras de negócio,
  arquitetura e segurança oficiais do projeto.

## Fluxo de trabalho

1. Inspecione estado do repositório, RF, dependências e documentação relevante.
2. Implemente a menor mudança completa que satisfaça os critérios, preservando trabalho existente.
3. Atualize na mesma entrega a documentação afetada, incluindo banco, OpenAPI, README, ADRs e changelog conforme aplicável. Descreva apenas recursos implementados e altere documentos oficiais somente com decisão explícita.
4. Aplique a estratégia de testes e qualidade abaixo.
5. Registre `docs/rf/RFxxx.md` com resumo, arquivos, decisões e critérios de aceitação. Inclua os testes criados ou atualizados, comandos executados, resultados reais, falhas e respectivas correções. Registre as validações pertinentes que ficaram pendentes, com justificativa técnica, condições para execução futura, limitações e riscos. Distinga os resultados desta entrega de validações anteriores ou futuras. Inclua somente suítes pertinentes à alteração.

Os RFs devem concentrar-se em objetivos, regras de negócio, comportamentos esperados, requisitos técnicos específicos, restrições de segurança, limites de escopo, critérios de aceitação e validações próprias da funcionalidade. Consulte este arquivo e as skills aplicáveis para as diretrizes permanentes. Defina a implementação e os cenários de teste dentro dos contratos e das decisões arquiteturais aprovadas. RFs críticos podem exigir validações adicionais ou mais rigorosas.

## Estratégia de testes e qualidade

Planeje a cobertura e o momento de execução separadamente. Avalie os componentes alterados, dependências diretas e indiretas, regras de negócio, riscos de regressão e segurança, integridade dos dados e impacto arquitetural. Execute toda validação necessária no momento apropriado. Use apenas dados e chaves sintéticos nos testes.

### Nível 1 — Validações obrigatórias

- A cada alteração de código, crie ou atualize os testes unitários e automatizados pertinentes. Cubra cenários positivos, negativos e de fronteira conforme a complexidade, o comportamento esperado e o risco. Dimensione a cobertura sem cotas arbitrárias de testes.
- Durante a implementação, execute os testes relacionados às mudanças. Antes de concluir um RF com alterações de código, execute a suíte padrão de regressão (RSpec) e as verificações pertinentes de qualidade e padronização, como RuboCop. Reserve a regressão padrão para a conclusão ou para momentos em que ajude a investigar um problema.

### Nível 2 — Validações conforme impacto

Execute as validações especializadas quando a alteração puder afetar direta ou indiretamente as garantias que elas verificam, mesmo que tenham passado em outro RF. Use a tabela como referência e inclua outras validações quando os riscos ou as dependências exigirem.

| Validação | Quando executar |
| --- | --- |
| Integração PostgreSQL | Alterações em persistência, consultas, constraints ou transações |
| Migrations | Alterações no schema |
| Rollback de migrations | Quando relevante para a segurança da migração |
| Concorrência | Mudanças que possam afetar operações concorrentes |
| Escalabilidade horizontal | Mudanças em mecanismos distribuídos ou compartilhados |
| Múltiplas réplicas | Mudanças que possam comprometer o funcionamento entre instâncias |
| Integração SeaweedFS/S3 | Alterações no armazenamento ou na infraestrutura correspondente |
| Interoperabilidade criptográfica | Alterações em contratos ou implementações criptográficas |
| Segurança específica | Mudanças em autenticação, autorização ou operações sensíveis |
| Brakeman | Alterações pertinentes à análise de segurança ou exigências da CI |
| Bundler Audit | Alterações de dependências ou exigências da CI |
| OpenAPI Validator | Alterações nos contratos HTTP ou exigências da CI |
| Docker Compose | Alterações em arquivos ou mecanismos de infraestrutura |
| Processamento assíncrono | Alterações em jobs, filas ou mecanismos relacionados |
| Integrações externas | Alterações nos contratos ou adaptadores correspondentes |

### Nível 3 — Validações de homologação

Planeje carga, desempenho, stress, jornadas end-to-end completas, alta disponibilidade, recuperação de desastres, backup e restauração, segurança abrangente, regressão completa das suítes especializadas e homologação de fornecedores externos e infraestrutura de produção nos marcos apropriados. Antecipe essas validações quando forem necessárias para comprovar uma mudança ou investigar um risco relevante. Toda postergação exige justificativa técnica e registro da condição para execução futura.

### Preservação da qualidade e integração contínua

- Preserve a finalidade e a cobertura necessárias dos testes existentes. Para mudanças legítimas de comportamento, atualize os testes correspondentes e documente a justificativa. Remover ou desabilitar testes para acelerar a execução ou obter aprovação, enfraquecer asserções sem justificativa técnica e reduzir artificialmente a cobertura são práticas proibidas.
- Use testes reais quando forem necessários para comprovar a garantia. Trate falhas de regressão e registre falhas, limitações e riscos identificados. Declare como aprovadas somente as validações efetivamente executadas com sucesso.
- Preserve todas as verificações obrigatórias da CI, independentemente da seleção local. Suítes especializadas podem ter execução seletiva por componentes modificados, dependências afetadas, mudanças de infraestrutura, disparos manuais ou marcos de homologação. Alterações futuras nos workflows exigem justificativa técnica e aprovação no RF correspondente.

## Eficiência

Use buscas direcionadas e evite repetir a leitura de documentos. Priorize os testes que comprovam as garantias afetadas e os cenários exigidos pelo RF. Tempo e consumo de tokens jamais justificam omitir uma validação necessária.

## Simplicidade e eficiência

- Priorize KISS e YAGNI.
- Considere os recursos limitados da infraestrutura inicial.
- Aplique controles proporcionais à criticidade do recurso.
- Utilize funcionalidades nativas da stack sempre que suficientes.
- Evite abstrações, serviços e dependências prematuras.
- Trabalhe diretamente no repositório correto.
- Reutilize imagens e ambientes de testes quando seguro.
- Execute testes direcionados durante a implementação.
- Execute a regressão padrão após estabilizar a alteração.
- Diagnostique a causa de falhas antes de repetir validações.
- Não repita suítes aprovadas quando suas garantias
  não tenham sido afetadas por alterações posteriores.
- Preservar verificações da CI não significa reproduzir
  indiscriminadamente toda a CI no ambiente local.
- Limite a documentação e os relatórios ao escopo afetado.
- Não amplie o escopo para resolver problemas hipotéticos.
- Preserve integralmente as garantias críticas de segurança.
