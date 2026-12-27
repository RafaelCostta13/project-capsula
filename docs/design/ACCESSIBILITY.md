# Projeto Cápsula — Acessibilidade e responsividade v1.0

**27/12/2026 | Meta WCAG 2.2 AA, não declaração de conformidade.** Aplicável a Web e Admin. Base visual aprovada; testes reais na implementação.

## 1. Contraste
Referência: [WCAG 2.2](https://www.w3.org/TR/WCAG22/), 1.4.3 e 1.4.11. Texto comum mínimo 4,5:1; texto grande 3:1 (18pt/24px normal ou 14pt/~18,67px bold); componentes e gráficos necessários à compreensão/identificação, 3:1 contra cores adjacentes pertinentes. Não arredondar resultado insuficiente para aprovar. Testar estados, transparência, imagem, gradiente e foco separadamente.

Razões calculadas para cores sólidas pela luminância relativa sRGB, apresentadas arredondadas:
| Par (frente/fundo) | Razão | Uso |
|---|---:|---|
| #E7FAF7 / #082D40 | 13,30 | texto principal |
| #E7FAF7 / #16465D | 9,39 | texto principal |
| #87A8C5 / #082D40 | 5,78 | texto secundário permitido |
| #87A8C5 / #16465D | 4,08 | NÃO texto comum |
| #BFD8E2 / #16465D | 6,83 | texto secundário corrigido |
| #BFD8E2 / #20546B | 5,56 | texto secundário elevado |
| #082D40 / #46DEC1 | 8,55 | botão dark |
| #46DEC1 / #E7FAF7 | 1,56 | NÃO texto/controle relevante |
| #FFFFFF / #007E74 | 4,96 | botão light |
| #007E74 / #E7FAF7 | 4,58 | destaque textual |
| #007E74 / #D5EFEC | 4,10 | NÃO texto comum elevado |
| #006D65 / #D5EFEC | 5,15 | destaque textual elevado light |
| #45677A / #E7FAF7 | 5,59 | texto secundário light |
| #527D93 / #16465D | 2,28 | NÃO borda necessária |
| #7295A8 / #16465D | 3,18 | borda necessária de controle |
| #7295A8 / #20546B | 2,59 | NÃO borda necessária elevada |
| #87A8C5 / #20546B | 3,32 | borda necessária elevada (não texto comum) |
| #34D399 / #16465D | 5,28 | sucesso texto |
| #FBBF24 / #16465D | 6,08 | aviso texto |
| #FDA4AF / #16465D | 5,37 | erro texto corrigido |
| #93C5FD / #16465D | 5,63 | info texto corrigido |

#FB7185 e #60A5FA originais servem para ícones sobre Ocean Depth quando atendem 3:1, mas não para texto pequeno (3,77 e 3,99). Na superfície elevada dark, #34D399 e #FDA4AF ficam abaixo de 4,5; usar texto principal neutro + ícone/estado, ou variante validada. #2CC1A6 pressed é fundo de botão com texto Deep Ocean, não texto comum sobre Ocean Depth. Badges com fundos translúcidos exigem cálculo composto; use rótulo neutro se necessário. Não confundir resultado de pares de cor com conformidade da tela inteira.

## 2. Teclado e foco
- Ordem lógica de Tab/Shift+Tab; Enter ativa links/botões, Espaço ativa botões/controles, setas conforme padrão de widget, Escape fecha quando aplicável.
- Foco visível (focus-visible, ring-2, ring-offset-2 ou outline equivalente) com contraste suficiente, não recortado/obscurecido por sticky headers ou bottom navigation. Não remover outline sem substituto.
- Skip link, landmarks header/nav/main/footer, headings hierárquicos. Estado ativo aria-current; botões com nome acessível; SVG decorativo aria-hidden.
- Diálogo: título acessível, foco inicial adequado, trap e retorno ao acionador; fundo não interativo enquanto modal. Drawer/menu operáveis por teclado e toque.
- Tooltip não pode conter única instrução essencial. Erros e mudanças de estado anunciados de modo adequado (aria-live/role status/alert conforme contexto, sem anúncios repetitivos).

## 3. Formulários, mídia e feedback
Labels associados; instruções antecipadas; identificação de obrigatório em texto; erros específicos e associados ao campo/summary; tratar sugestões quando conhecidas. Não impedir colar senha nem gerenciadores; autocomplete apropriado; acessibilidade de autenticação 2FA e recuperação. Validar informações financeiras/críticas antes de confirmação.
Upload funciona sem arrastar/soltar. Player de revisão e abertura com controles acessíveis, teclado, sem autoplay forçado; não acessar conteúdo selado para acessibilidade. Avaliar obrigações de alternativas de mídia no contexto de vídeos privados enviados por usuários; não introduzir transcrição/análise automática de memórias como consequência do design (RN-007/026), e produzir alternativas para conteúdo instrucional próprio quando aplicável. Pendência de homologação.
Não usar somente cor, movimento, ícone ou som para feedback. Sem progressos fictícios; estados carregando, vazio e erro distintos. Não exigir movimento ou gestos complexos sem alternativa.

## 4. Responsividade
Breakpoints do CORE. Mobile: 16px margem, catálogo 1 coluna, formulários uma coluna; sm 2 colunas quando adequado; lg 3 colunas ou mais conforme espaço; desktop 32px margens. Drawer admin e navegação Web mobile. Tabelas com rolagem horizontal localizada quando necessárias; informações essenciais acessíveis. Sem rolagem bidirecional geral a 320 CSS px, salvo exceções WCAG. Zoom/ampliação de texto 200%, reflow, orientação flexível.
Alvo preferencial 44×44 CSS px em ações touch; WCAG 2.2 AA 2.5.8 mínimo 24×24 CSS px com exceções previstas. Separar ícone de área clicável. Testar bottom navigation/headers fixos para não cobrir foco ou conteúdo.

## 5. Movimento
Respeitar prefers-reduced-motion (motion-reduce:animate-none, motion-reduce:transition-none; motion-safe quando apropriado). Estado estático completo, sem flashes, sem animar dados críticos de forma que dificulte leitura. Ver MOTION_DESIGN.md.

## 6. Validação no desenvolvimento
Ferramentas de referência: Lighthouse, axe-core, Playwright, Chrome DevTools, WAVE, NVDA e leitor de tela/navegadores disponíveis. Testes automatizados não provam conformidade integral. Testes unitários e automatizados pertinentes em alterações; auditorias abrangentes e testes de dispositivos conforme impacto e pré-homologação.
- [ ] Contraste de todos os estados/temas, inclusive badges e foco.
- [ ] Keyboard-only, leitor de tela, labels, landmarks, nomes, erros e foco.
- [ ] Mobile/touch, 320 CSS px, 200% de texto, tamanhos intermediários; sem conteúdo sobreposto.
- [ ] Formulários e jornadas críticas, pagamento e selamento: erro/concorrência/indisponibilidade.
- [ ] Movimento reduzido e acesso à informação sem animação.
- [ ] Auditoria automatizada e revisão manual das jornadas críticas; documentar falhas, critérios, correções e testes não executados.

A fase de design não homologou WCAG. O HTML demonstra a composição, não garante conformidade.
