# Design System Core — padrões reutilizáveis

**Versão 1.0 — 27/12/2026** | Base compartilhada para produtos compatíveis. Não define a identidade cromática ou a família tipográfica de nenhum produto.

## 1. Princípios
- Reutilizar padrões existentes antes de criar alternativas. Usar Tailwind CSS como primeira opção para projetos web compatíveis, Flowbite para componentes e Flowbite Icons para iconografia. Uma necessidade técnica real pode justificar exceção documentada e aprovada.
- Personalizar a identidade via tema e tokens semânticos; não introduzir valores arbitrários repetidos, CSS global conflitante ou uma biblioteca concorrente de componentes sem justificativa.
- Usar componentes da biblioteca compatíveis com a stack e verificar a documentação da versão instalada. Preferir integração idiomática ao framework; não presumir que toda API de componente HTML tem equivalente Vue.
- Identidade visual, escalas especiais e composição de cores pertencem ao DESIGN_SYSTEM.md do produto. Não impor uma paleta ou fonte global.
- Usabilidade, acessibilidade, responsividade, privacidade e estados de interface fazem parte da entrega.

## 2. Fundamentos nativos
Valores em px são referências com raiz de 16 px; implementar em rem/unidades relativas quando apropriado. Manter escala Tailwind da versão adotada.

| Valor | Utilitário de referência | Uso típico |
|---|---|---|
| 4 | gap-1 / p-1 | microespaço |
| 8 | gap-2 / p-2 | ícone + texto |
| 12 | gap-3 / p-3 | grupos de ações |
| 16 | gap-4 / p-4 | campos, padding mobile |
| 20 | gap-5 / p-5 | grupos intermediários |
| 24 | gap-6 / p-6 | cards, grupos de conteúdo |
| 32 | gap-8 / p-8 | separação e margens desktop |
| 40 | gap-10 | distância intermediária |
| 48 | gap-12 | seções |
| 64 | gap-16 | seções amplas |
| 80 | gap-20 | composição editorial |
| 96 | gap-24 | grandes seções comerciais |

| Arredondamento | Tailwind de referência |
|---|---|
| 0 px | rounded-none |
| 4 px | rounded-sm (confirmar versão; v4 rounded-xs corresponde a 2 px) |
| 8 px | rounded-lg |
| 12 px | rounded-xl |
| 16 px | rounded-2xl |
| 24 px | rounded-3xl |
| circular/pill | rounded-full |

Utilizar bordas de 1 px e foco visível distinto. Sombra nativa discreta quando necessária; preferir separação por superfícies e bordas, especialmente em dark mode. Não criar escala paralela.

## 3. Responsividade
Mobile First na implementação, mesmo quando a experiência principal é desktop. Breakpoints padrão, sem personalização salvo necessidade comprovada.

| Base | sm | md | lg | xl | 2xl |
|---|---|---|---|---|---|
| sem mínimo | 40rem / 640px | 48rem / 768px | 64rem / 1024px | 80rem / 1280px | 96rem / 1536px |

- Grid/Flexbox nativos. Exemplo: `grid grid-cols-1 gap-6 sm:grid-cols-2 lg:grid-cols-3`.
- Margens de referência 16px mobile, 32px desktop; limitar linha de leitura/comprimento de formulários de acordo com o contexto.
- Evitar largura fixa que cause recorte; testar reflow a 320px CSS e zoom de texto 200%. Tabelas intrinsecamente bidimensionais podem ter rolagem localizada.
- Controles principais touch: preferir 44×44 CSS px; mínimo conforme WCAG aplicável.

## 4. Componentes e comportamento
- Usar Button, Input, Select, Checkbox, Radio, Toggle, Navbar, Sidebar, Drawer, Dropdown, Modal, Table, Pagination, Tabs, Accordion, Breadcrumb, Alert, Toast, Tooltip, Skeleton, Spinner, Progress e Stepper de Flowbite quando adequados.
- Criar componentes específicos de negócio por composição; wrappers apenas quando adicionam contrato/consistência/testabilidade, nunca obrigatoriamente para todos os elementos.
- Um CTA principal por contexto; ações secundárias outline/secondary, ações terciárias ghost. Destrutivas claramente identificadas e confirmadas conforme risco.
- Formulários com labels reais, ajuda e erros associados, estados normal/foco/preenchido/inválido/desabilitado/loading. Não depender de placeholder ou cor.
- Listagens com busca, filtros, contagem, paginação e estados independentes (loading, vazio, erro, carregado); grandes volumes paginados no backend.
- Modais e drawers: foco gerenciado, Escape quando possível, retorno de foco, nomes acessíveis. Não confundir feedback visual com execução confirmada.
- Preferir HTML semântico e APIs nativas. Verificar comportamento real por teclado, leitores de tela e touch.

## 5. Tokens e implementação
- Centralizar cores semânticas (background, surface, text-primary, text-secondary, primary, on-primary, border, success/warning/error/info), fontes e variantes de tema.
- Classes nativas para spacing, radius, grid, flex, breakpoints, shadows e transições. Se configurar tema v4 via CSS, manter tokens CSS e mapeamento @theme compatíveis; se versão diferente, usar mecanismo apropriado. Não copiar configuração de outra versão.
- Não duplicar valores em componentes. Derivar utilitários e nomes de tokens de uma única fonte de verdade do produto.
- Preferir auto-hospedar fontes licenciadas, WOFF2 e fallback sistema; não depender de um CDN sem avaliação de privacidade, licença e desempenho.
- Animações de interface 150–300ms, feedback imediato; respeitar prefers-reduced-motion. Ver MOTION_DESIGN.md de cada produto.

## 6. Validação e manutenção
Antes de entregar uma alteração: testes unitários e automatizados pertinentes; revisar estados, tema, contraste, teclado, responsividade. Auditorias completas e testes pesados conforme impacto, não indiscriminadamente a cada RF. Atualizar docs/ADRs quando houver decisão de mudança; registrar exceções, testes executados e não executados.

Referências de consulta: [Tailwind CSS](https://tailwindcss.com/docs), [Flowbite](https://flowbite.com/docs/getting-started/introduction/), [Flowbite Vue](https://flowbite.com/docs/getting-started/vue/), [Flowbite Icons](https://flowbite.com/icons/), [WCAG 2.2](https://www.w3.org/TR/WCAG22/). Fixar versões compatíveis durante implementação.
