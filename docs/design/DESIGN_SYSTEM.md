# Projeto Cápsula — Design System v1.0

**Consolidado em 27/12/2026.** Base conceitual aprovada pelo responsável; homologação técnica durante F05/F06. Aplica-se a Capsule Web e Capsule Admin, com aplicações independentes e mesma identidade. Ler [DESIGN_SYSTEM_CORE.md](DESIGN_SYSTEM_CORE.md) antes deste arquivo.

## 1. Identidade e composição
Digital Ocean: jovem, futurista, sofisticada, humana e tecnológica. A metáfora é o tempo e a preservação, não o oceano literal. Evitar visual gamer/neon excessivo, ondas marítimas literais, efeitos decorativos, cartões aninhados sem necessidade e gradientes como padrão.

| Cor | Hex | Papel |
|---|---|---|
| Deep Ocean | #082D40 | dominante escura |
| Ocean Depth | #16465D | superfície secundária escura |
| Digital Aqua | #46DEC1 | ação/destaque da marca |
| Blue Mist | #87A8C5 | apoio gráfico e texto em fundo dominante quando contrastado |
| Ocean Foam | #E7FAF7 | texto claro e fundo claro |
| Sunset Peach | #FFB38A | destaque emocional pontual |

Regra 60-30-10 aprovada: 60% base, 30% superfícies e 10% ações/destaques, como peso visual de referência; não contar pixels nem suprimir feedback semântico. Peach integra a parcela de destaque quando utilizado. Não usar aqua em grandes superfícies indiscriminadamente. Neutros de texto e borda são auxiliares.

## 2. Temas
Dark como identidade principal e padrão inicial; Light alternativo. Preservar contraste, hierarquia e estrutura em ambos. Sugestão de implementação: persistir preferência não sensível do usuário e oferecer controle de alternância acessível. Não usar modo de cor como mecanismo de segurança.

| Token semântico | Dark | Light |
|---|---|---|
| background | #082D40 | #E7FAF7 |
| surface | #16465D | #FFFFFF |
| surface-raised | #20546B | #D5EFEC |
| text-primary | #E7FAF7 | #082D40 |
| text-secondary | #BFD8E2 | #45677A |
| primary | #46DEC1 | #007E74 |
| on-primary | #082D40 | #FFFFFF |
| primary-hover | #65E8CF | #006D65 |
| primary-pressed | #2CC1A6 | #005A53 |
| border-control | #7295A8 | #56788A |
| border-on-raised | #87A8C5 | #56788A |
| accent-emotional | #FFB38A | #A54C23 |
| success | #34D399 | #047857 |
| warning | #FBBF24 | #875300 |
| error | #FDA4AF | #BE123C |
| info | #93C5FD | #1D4ED8 |

O JSON entrega os valores consumíveis por tema. As variantes auxiliares, inclusive hover/pressed claros e borda elevada, são decisões de consolidação técnica, não mudanças da paleta da marca. Restrições contextuais em ACCESSIBILITY.md: token não é licença para qualquer combinação. Em superfície elevada escura, sucesso/erro podem funcionar como ícone + texto neutro; no claro elevado, usar #006D65 para texto de destaque. Não utilizar #46DEC1 com texto branco. Não usar #87A8C5 para texto pequeno em Ocean Depth. Controles em dark sobre superfície elevada precisam de border-on-raised.

## 3. Tipografia
League Spartan (display/títulos/datas/contagem); Manrope (interface). Ambas fontes selecionadas. Carregar as fontes reais, não simular pesos inexistentes. Usar fallback system-ui, sans-serif; preferir WOFF2 local com licença preservada. Logotipo ainda indefinido. Caixa alta em chamadas comerciais curtas, não em formulários e textos corridos. Números tabulares quando suportados e validados.

| Estilo | Família | Peso | Desktop | Mobile | Line-height referência |
|---|---|---:|---:|---:|---:|
| Display | League Spartan | 900 | 64px | 44px | 1.05 |
| H1 | League Spartan | 800 | 48px | 36px | 1.15 |
| H2 | League Spartan | 700 | 36px | 28px | 1.2 |
| H3 | League Spartan | 600 | 28px | 24px | 1.25 |
| H4 | League Spartan | 600 | 22px | 20px | 1.3 |
| Body | Manrope | 400 | 16px | 16px | 1.6 |
| Body small | Manrope | 400 | 14px | 14px | 1.5 |
| Label | Manrope | 600 | 14px | 14px | 1.4 |
| Button | Manrope | 700 | 14px | 14px | 1.25 |
| Caption | Manrope | 500 | 12px | 12px | 1.5 |

Escala de identidade e line-height são referência inicial; mapear para utilitários/tokens Tailwind sem proliferar classes arbitrárias. Hero editorial pode escalar acima do Display em composição específica (protótipo); permitir quebra natural. Nenhum truncamento de informação crítica. Testar letras acentuadas, numerais e zoom. Caption não é tamanho padrão para conteúdo importante.

## 4. Espaçamento, superfícies, bordas
Escala do CORE, sem nova escala: ícone texto 8px, entre botões 12px, campos 16px, cards padding/gap 24px, seções 48px, seções comerciais amplas 96px. Mobile 16px margem e cards podem ter padding 16px. Desktop 32px margem (container de leitura limitado quando necessário).
- Inputs e botões 8px; cards admin 12px; cards comerciais 16px; modais 16px; banners especiais 24px.
- Camadas base, surface e surface-raised; borda discreta em áreas decorativas, contraste suficiente quando identifica controle.
- Sombras leves nativas; flat design, sem glassmorphism como padrão.
- Ícones Flowbite Icons: manter família consistente; decorativos aria-hidden e botões icon-only com nome acessível. Tamanho de referência 16px compacto, 20px comum, 24px destaque; área de acionamento distinta do desenho.

## 5. Layouts
Web: público/área autenticada com Navbar; área do cliente sem sidebar administrativa. Catálogo usa grid responsivo e cards. Espaçamento amplo, ações claras, informações privadas acessíveis apenas no contexto autorizado. Menu mobile colapsável, bottom navigation autenticada como referência, ocultada no fluxo de checkout se houver retorno seguro.

Admin: Navbar, sidebar agrupada e conteúdo principal. Header 64px (h-16); sidebar expandida 256px (w-64), recolhida 64px (w-16); padding/gap 24px; Drawer no mobile. Priorizar densidade compacta equilibrada, tabelas e indicadores. Protótipo usa sidebar recolhida 72px; em produção, usar 64px como default de design e ajustar se necessário para acessibilidade.

Layouts conceituais: PublicLayout, AuthLayout, CustomerLayout, CheckoutLayout, AdminLayout, ErrorLayout. Não obrigar nomes de arquivos quando arquitetura do projeto indicar outra organização; nunca compartilhar sessão ou superfície de autorização entre aplicações.

## 6. Implementação
Vue 3 + TypeScript + Vite + Vue Router; Pinia quando necessário; Tailwind CSS, Flowbite e Flowbite Icons. Versões compatíveis definidas na implementação; o HTML usa Tailwind 4.1.10, mas isso não fixa versão de produção. Usar tokens, componentes reutilizáveis e APIs de biblioteca. O JSON é especificação independente de versão, não arquivo pronto de configuração Tailwind.
Regras complementares: COMPONENTS.md, UX_WEB.md, UX_ADMIN.md, ACCESSIBILITY.md, MOTION_DESIGN.md e BRAND_IDENTITY.md. Em conflitos funcionais, prevalecem regras oficiais e contratos atualizados da API, não o protótipo. Não editar o código de produção a partir deste documento sem RF correspondente.
