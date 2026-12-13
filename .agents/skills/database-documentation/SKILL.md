---
name: database-documentation
description: Documenta o PostgreSQL e o modelo persistente Rails da Capsule API quando houver migrations, alterações de schema, constraints, índices, relacionamentos ou configuração de bancos e filas.
---
# Documentação do banco

## Entradas
Leia o RF e `docs/project/ARCHITECTURE.md` nas seções de persistência. Inspecione `db/schema.rb` ou `db/structure.sql`, migrations relevantes, modelos, `config/database.yml` e schema da fila, quando existirem. Não trate validação Rails como constraint SQL. Não execute consultas contra produção.

## Procedimento
1. Identifique bancos lógicos e tabelas afetadas, incluindo Solid Queue separadamente quando aplicável.
2. Registre tipos reais, nulabilidade, defaults, PK, FK, unicidade, índices, checks e comportamento de exclusão. Diferencie associações Rails e constraints físicas.
3. Documente finalidade, classificação de dados, invariantes, estados e concorrência pertinentes. Não inclua valores reais ou segredos.
4. Verifique migrations reversíveis ou declare irreversibilidade; avalie locks, backfill e compatibilidade durante rollout quando aplicável. Nunca altere migration histórica aplicada para mascarar divergência.
5. Compare documentação com schema efetivo; rode testes pertinentes e registre lacunas. Não invente tabelas ou dados.

## Saídas
- `docs/database/README.md`: índice, bancos, estratégia de migrations, isolamento e configuração lógica.
- `docs/database/SCHEMA.md`: catálogo de tabelas efetivamente existentes; dividir por domínio apenas quando necessário.
- ADR somente quando houver decisão arquitetural relevante.
- Relatório do RF com mudanças, testes e divergências.

## Critério de conclusão
Documentação e implementação consistentes; constraints e índices verificáveis; nenhum segredo; pendências claramente marcadas. Se não houver alteração persistente, não reescreva o catálogo.
