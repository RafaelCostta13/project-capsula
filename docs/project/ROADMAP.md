# Projeto Cápsula — Roadmap aprovado

**Versão:** 1.0 | **Data:** 06/12/2026

| Fase | Projeto/etapa | Situação | Entrega de referência |
|---|---|---|---|
| 00 | Planejamento geral | Consolidado nesta documentação | Especificação, regras, arquitetura, segurança, roadmap e pendências |
| 01 | Capsule Key Manager | Próxima | Utilitário offline, derivação e recuperação verificadas, interoperabilidade criptográfica |
| 02 | Capsule Video Lab | Pendente | Comparativos em dispositivos reais e escolha fundamentada de compressão |
| 03 | Capsule API | Pendente | Infraestrutura DEV, modelagem, autenticação, domínios, jobs e endpoints documentados |
| 04 | Design Studio | Pendente | Identidade visual e Design System, UX público e administrativo |
| 05 | Capsule Admin | Pendente | Administração privada, publicação, monitoramento, prorrogação e exclusão |
| 06 | Capsule Web | Pendente | Jornada pública responsiva completa |
| 07 | Integrações externas | Pendente | Pagamentos, storage frio, e-mail e WhatsApp selecionados e homologados |
| 08 | Homologação | Pendente | Segurança, integração, desempenho, recuperação e jornadas críticas |
| 09 | Produção | Pendente | Infraestrutura definitiva, condições legais/financeiras e autorização de lançamento |

## Dependências e condução
Fases 01 e 02 podem avançar independentemente; resultados informam a API e a integração web. Pesquisas de fornecedores e sustentabilidade acontecem em paralelo, sem comprometer decisões ainda pendentes. Fases podem sobrepor-se quando contratos e dependências estiverem claros. Não há cronograma de datas ou orçamento aprovado.

## Critérios de avanço (referência para detalhamento nos chats)
- F01: derivação determinística, vetores conhecidos, recuperação testada, formato documentado e compatibilidade Ruby/Python.
- F02: medições reproduzíveis em dispositivos reais, qualidade visual e compatibilidade; estratégia de contingência validada.
- F03–06: RFs aprovados, testes pertinentes e contratos OpenAPI atualizados; isolamento administrativo validado.
- F07: fornecedores e condições aprovados; testes sandbox e falhas/reenvios; sem transações reais em teste.
- F08: homologação integrada, testes de acesso indevido, abertura temporal, criptografia, restauração, perda de cópia e exclusão autorizada.
- F09: revisão legal e financeira, backups e restauração testados, monitoramento, segurança operacional e aprovação explícita do responsável.

## Homologação progressiva

Os marcos H01 a H08 registram evidências por domínio durante o desenvolvimento. H01 e H02 têm validação parcial em DEV. H03 inclui o RF012 e depende de catálogo e das integrações futuras para conclusão. H08 corresponde à homologação integrada da fase F08. [Plano de homologação](HOMOLOGATION_PLAN.md)

## Organização dos chats
Manter este chat para decisões estratégicas. Criar chats por fase/projeto; arquitetura detalhada, banco de dados, backend, design, segurança e infraestrutura podem ter subchats próprios. Usar os seis documentos como fonte de referência e atualizar decisões quando aprovadas. Cada projeto terá seus RFs, AGENTS.md e skills adequadas. Não iniciar implementação neste chat de planejamento.
