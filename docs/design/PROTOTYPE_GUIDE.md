# Projeto Cápsula — Guia do protótipo aprovado v1.0

**27/12/2026 | Referência visual, não código de produção.**

## Arquivos
- [Projeto_Capsula_Prototipo.html](prototype/Projeto_Capsula_Prototipo.html): cópia da revisão 1 da referência aprovada, preservada sem alteração.
- [home.png](prototype/home.png): captura pública de referência.
- [admin.png](prototype/admin.png): captura administrativa.
- [mobile.png](prototype/mobile.png): captura mobile de referência.

Aprovação visual registrada no chat do Design Studio. Capturas são referências históricas, não novas renderizações da revisão 1. No pacote, não há ativos de logo definitivo ou fontes instaláveis.

## Executar
1. Extraia o ZIP e abra prototype/Projeto_Capsula_Prototipo.html no Chrome ou Edge.
2. Explore o Web e use o seletor de demonstração Web/Admin na barra superior.
3. Para entrar em uma conta, use os campos fictícios preenchidos. Admin: código de demonstração 123456.
4. Alterne tema, navegue pelo catálogo, use pesquisa, realize o fluxo de depósito fictício, avalie memórias seladas, disponíveis e expiradas. No Admin, examine os módulos e confirme apenas simulações.
5. Recarregue ou reinicie a demonstração para voltar aos dados de exemplo.

Não use credenciais reais, vídeos pessoais, dados de cartão ou códigos reais. O upload é local e a prévia fictícia não reproduz vídeo real. Não há chamadas para backend, armazenamento, criptografia, pagamento, envio de mensagens ou autenticação real. O estado é volátil.

## Mapa rápido para Codex
| Área | Referência |
|---|---|
| Landing e catálogo | #/ e #/catalogo, #/catalogo/2030 |
| Auth Web | #/login, #/cadastro, #/verificar, #/recuperar |
| Área do cliente | #/conta, #/memorias, #/perfil, #/notificacoes |
| Memórias | #/memorias/DEP-000184 (selada), #/memorias/DEP-000182 (disponível), #/memorias/DEP-000181 (expirada) |
| Nova memória | CTA Participar no detalhe, login e #/checkout; seis etapas |
| Admin | #/admin, #/admin/2fa |
| Gestão | #/admin/capsulas, #/admin/capsulas/nova, #/admin/depositos, #/admin/usuarios |
| Operações | #/admin/pagamentos, #/admin/notificacoes, #/admin/aberturas, #/admin/prorrogacoes, #/admin/exclusoes |
| Sistema | #/admin/monitoramento, #/admin/auditoria, #/admin/configuracoes |

Rotas de hash pertencem à demonstração. Consultar UX_WEB/UX_ADMIN para telas e regras.

## O que reproduzir
Organização e hierarquia, composição Digital Ocean 60-30-10, layout público/admin, navegação responsiva, superfícies, contrastes corrigidos, estilo de cards, formulários, tabelas e fluxo de etapas. Não buscar igualdade pixel a pixel quando a fonte real ou a acessibilidade exigirem ajuste. Usar League Spartan + Manrope auto-hospedadas após obtenção de arquivos licenciados. Consultar o HTML e capturas para orientação, e os documentos para comportamento.

## O que não copiar
- HTML estático com Tailwind 4.1.10 compilado, CSS e JavaScript local; não é aplicação Vue/Flowbite funcional real. A instalação das bibliotecas estava indisponível no ambiente original. Fontes declaradas sem arquivos incorporados, portanto fallback possível. Ícones gráficos de demonstração devem ser substituídos pelos Flowbite Icons apropriados.
- Seletor Web/Admin, banner de laboratório, mensagens de teste, autenticação fictícia, mocks e preços/anos/contagens fixos; nenhum desses é parte da produção.
- #/checkout avança por botões simulados; não usar isso como fluxo de autorização, progressos fixos, prova de criptografia ou pagamento. A prévia local não é compressão/validação real.
- Dados ilustrativos de memória expirada, prorrogação, abertura e exclusão não são uma base temporal consistente nem contratos de API. Usar datas e estados do servidor; não replicar o calendário estático de referência.
- O HTML simplifica recuperação, cadastro, verificação, publicação, conciliação, deletar/executar worker e outras operações. Implementar RFs e regras de negócio, não simplificações do mock.
- O símbolo, nome interno e grafismos são provisórios. Não usar como logo comercial definitivo.

## Testes e homologação
Na entrega anterior houve relato de testes Chromium de navegação, pesquisa, checkout simulado, 2FA, módulos admin, criação/publicação simulada, autorização/exclusão simulada, tema, largura 390px e ausência de erros JS no cenário testado. Não representam testes reais de API, pagamentos, segurança, redundância ou conformidade WCAG. Nesta consolidação foi conferida a revisão atual do HTML (estrutura, rotas, cores, ausência de dependências remotas identificadas e integridade do pacote); os testes de navegador não foram reexecutados nesta revisão. Não atribuir os resultados anteriores à revisão atual sem repetir testes.

## Orientação para RF visual
1. Identificar tela/jornada e documentação oficial vigente.
2. Consultar DESIGN_SYSTEM_CORE, DESIGN_SYSTEM, DESIGN_TOKENS e COMPONENTS; ler UX correspondente, ACCESSIBILITY e MOTION quando pertinentes.
3. Consultar protótipo/captura da área. Implementar no código oficial com Vue/TS/Vite/Router/Tailwind/Flowbite, API real e autorização backend.
4. Testar comportamento, casos-limite, estados de erro, tema, resolução e acessibilidade; comparar visualmente com referência.
5. Atualizar documentação e registrar divergências justificadas; não transformar proposta em nova regra de negócio. RF em único bloco Markdown, critérios de aceitação; sem prescrever branch (responsável controla).
