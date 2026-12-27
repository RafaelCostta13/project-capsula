# Projeto Cápsula — Catálogo de componentes v1.0

**27/12/2026 | Padrões de design aprovados como base; implementação e API dos componentes a validar.** Usar Flowbite + Tailwind antes de criar CSS/JS próprios. Nomes abaixo são orientação, não exigência de wrapper Vue.

## 1. Catálogo comum
| Componente de referência | Base | Regras de uso e estados |
|---|---|---|
| AppButton | Button | primary sólido, secondary, outline, ghost, destructive; default/hover/active/focus/disabled/loading; evitar duplicar envios |
| AppInput | Input | label acima, valor/placeholder, ajuda, erro associado, read-only diferente de disabled; autocomplete adequado |
| AppSelect | Select | label, opções explicitas, placeholder não selecionável se obrigatório, erro e disabled |
| Checkbox/Radio/Toggle | Flowbite forms | área de clique no label, foco visível, agrupamento semântico, sem trocas inesperadas |
| Card | Card | 12px Admin, 16px comercial, padding 24px (16px mobile); não aninhar sem necessidade |
| AppTable | Table | headings semânticos, texto 14px, px-4 py-3, ordenação indicada, linhas com divisória leve; scroll localizado |
| AppPagination | Pagination | contagem/intervalo, anterior/próxima, estado atual; 10/25/50 por página como opções de referência |
| Search/Filters | Search Input, Dropdown, Select | busca com label, filtros resetáveis; redefinir página, preservar foco e tratar resultado vazio |
| AppModal | Modal | informativo, confirmação comum ou crítica; cancelar/fechar claros, foco gerenciado; destrutivo exige autorização real |
| AppDrawer | Drawer | detalhes rápidos, filtros, menu mobile; página dedicada para tarefa extensa |
| AppDropdown | Dropdown | opções legíveis, ícones auxiliares, escape/foco, não ocultar única ação essencial |
| AppToast / AppAlert | Toast / Alert | toast para feedback temporário; alert persistente para falha crítica/financeira; anúncio acessível |
| AppStepper | Stepper | etapa atual, concluídas e restantes; avanço validado; Mobile simplifica sem perder contexto |
| AppProgress | Progress Bar | percentual somente se mensurável; spinner/texto quando indeterminado |
| AppSkeleton | Skeleton | mesma geometria do conteúdo, loading não equivale a vazio |
| AppTooltip | Tooltip | informação complementar, teclado/touch, não ser única fonte de instrução essencial |
| AppAccordion | Accordion | títulos claros, expansão controlável e estado acessível |
| Navigation | Navbar/Sidebar/Bottom Navigation/Breadcrumb | navegação ativa, aria-current, Drawer mobile, sem dependência de cor |
| Error/Empty | Alert + composição de layout | mensagem contextual, ação de recuperação ou CTA legítimo, não exibir estado vazio em erro de API |

## 2. Especificações de interação
- Botões: arredondamento 8px. Alturas nativas de referência: small 32px (compacto desktop), medium 40px, large 48px, XL 56px. Exemplo de alvo touch 44px (min-h-11 com raiz padrão). Não usar desabilitado como única proteção de ação.
- Primary: tokens primary/on-primary e variantes hover/pressed; outline e focus precisam de contraste. Destructive: fundo #BE123C e texto branco; identificar ação com nome específico. Loading: texto útil, evitar envio duplicado, aria-busy quando aplicável.
- Inputs: preferir altura 44px ou 48px, border-control, fundo conforme tema/contexto e foco visível. Mensagem de erro deve dizer como corrigir; não limpar dados válidos após erro.
- Badges: pill ou radius adequado, ícone + texto; sucesso, aviso, erro, informação ou neutro. Selado/disponível não são sinônimos. Cor deve complementar o rótulo, não substituí-lo. Usar variantes de contraste de ACCESSIBILITY.md.
- Tabelas: busca, filtro, ordenação e paginação server-side quando volume requer. Colunas e ações definidas por módulo e permissão. Não renderizar segredos, dados de cartão ou conteúdo de memória. Paginação/contagens coerentes com filtros. Se loading, não simular zeros.
- Modal crítico: explicar alvo e consequência, confirmar em duas etapas quando necessário (reautenticação/2FA conforme RF); cancelamento seguro; aguardar resposta do backend antes de indicar sucesso. A confirmação digitada “EXCLUIR” do protótipo é referência de UX, não contrato de autorização ou reautenticação.
- Estados: loading com feedback e ação bloqueada apenas quando necessário; erro distinguível de vazio; retry quando seguro/idempotente; indisponibilidade/parcialidade não deve aparecer “Operacional”.
- Upload: File Input / Dropzone, botão acessível sem drag-and-drop; duração até 60s. Mostrar arquivo, estado, erro, cancelar/substituir antes da aprovação quando permitido. Validar servidor independentemente. Limites técnicos/formatos a definir no Video Lab. Nunca exibir preview de conteúdo selado.

## 3. Componentes específicos de negócio
| Componente | Informações e comportamento |
|---|---|
| CapsuleCard | nome, capa/data, status público, quantidade agregada, preço por depósito, CTA; sem vagas limitadas ou identidade de terceiros |
| MemoryCard | título opcional, ID, cápsula/data, estado, metadados autorizados; nenhuma miniatura do conteúdo selado |
| MemoryCountdown | data de abertura e tempo restante com hora do servidor; não autoriza acesso; não anunciar atualização por segundo a leitor de tela |
| VideoUploader | seleção local, progresso real, validação e feedback de falha; 60s máximo |
| VideoPreview | reproduzir vídeo processado durante revisão; aprovação explícita anterior ao pagamento |
| PreservationStatus | estado de criptografia/cópias/integridade confirmado por backend; não inventar progresso |
| SealingStatus | pagamento, preservação e selamento independentes; comprovante só após selo definitivo |
| MemoryOpening | data/prazo real, player e download somente se titular autorizado; mensagem privada; 90 dias e extensão excepcional conforme API |
| InfrastructureStatus | serviço, instante da última verificação, estado conhecido/desconhecido, falhas; não mostrar segredos |
| AdminOperationConfirm | ação, alvo, elegibilidade/validação adicional, estado assíncrono, auditoria; jamais acesso a vídeo |

## 4. Estados de domínio e fonte de verdade
Exemplos PT-BR de exibição, não enums definitivos da API: processamento (Aguardando, Processando, Concluído, Falha), pagamento (Pendente, Confirmado, Em conciliação, Recusado), preservação (Aguardando, Verificando, Verificada, Falha), memória (Selada, Disponível, Expirada, Aguardando autorização, Excluída). A API é fonte de verdade das transições e autorizações. Tratar estados desconhecidos de forma segura, sem promover automaticamente a sucesso.

## 5. Aceite
Cada componente deve demonstrar estados essenciais, contraste nos dois temas, navegação por teclado e responsividade. Testar operações críticas e erros, inclusive quando API muda estado entre render e ação. Usar referências oficiais de Flowbite e da versão instalada. Ver ACCESSIBILITY.md e MOTION_DESIGN.md.
