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

## Fluxo de trabalho
1. Inspecione estado do repositório, RF, dependências e documentação relevante.
2. Implemente a menor mudança completa que satisfaça os critérios, preservando trabalho existente.
3. Atualize documentação afetada na mesma entrega: banco, OpenAPI, README, ADRs, changelog e relatório conforme aplicável. Não descreva recursos inexistentes como implementados.
4. Execute testes unitários e automatizados pertinentes a toda alteração de código; RSpec, RuboCop e verificações de segurança conforme configuração do projeto. Integração, concorrência, E2E, carga, recuperação e testes criptográficos mais amplos conforme impacto e RF. Nunca usar dados ou chaves reais.
5. Registre `docs/rf/RFxxx.md`: resumo, arquivos, decisões, comandos e resultados reais, critérios de aceitação, testes não executados e motivo, limitações e pendências. Não declare sucesso sem evidência. Não altere documentos oficiais sem decisão explícita.

## Eficiência
Use buscas direcionadas, carregue skills sob demanda, evite repetir documentos e não execute suítes pesadas sem necessidade. Não economize em testes obrigatórios nem omita riscos para reduzir tokens.
