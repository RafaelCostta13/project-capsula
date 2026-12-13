# Projeto Cápsula — Regras de negócio

**Versão:** 1.0 | **Data:** 06/12/2026

As regras abaixo constituem a base aprovada, salvo indicação explícita de proposta ou pendência. IDs RN são identificadores documentais, não RFs de implementação.

## Cápsulas e depósitos
- **RN-001:** somente a administração cria cápsulas coletivas. Usuários escolhem entre as disponíveis; conteúdo individual e privado.
- **RN-002:** capacidade comercial ilimitada; múltiplos depósitos por usuário na mesma cápsula, cada um com identificação própria.
- **RN-003:** administração define data de abertura, sem horário personalizado inicial e sem prazo comercial máximo predefinido. Horário padrão à meia-noite em America/Sao_Paulo é proposta técnica ainda a ratificar; registrar instantes em UTC.
- **RN-004:** participação até o penúltimo dia anterior à abertura (referência discutida: 30/12/2027 para abertura 01/01/2028). Aplica-se o calendário de America/Sao_Paulo. Horário de corte e pagamentos em trânsito permanecem na PD-14.
- **RN-005:** após primeiro depósito pago, data de abertura não pode ser alterada; cápsula não pode ser excluída nem aberta antecipadamente no fluxo normal. Administração pode alterar nome, descrição, capa e preço de novas compras, e suspender novas vendas sem afetar depósitos existentes.
- **RN-006:** vídeo obrigatório de até 60 segundos; título opcional visível antes da abertura; mensagem opcional protegida até a abertura. Meta de tamanho final 30–40 MB; parâmetros finais dependem do Video Lab.
- **RN-007:** validação técnica do vídeo, inclusive formato, tamanho, duração, resolução, integridade e segurança do arquivo; sem reconhecimento facial, transcrição, análise por IA ou inspeção humana rotineira.
- **RN-008:** usuário confere e aprova o vídeo processado antes de pagar. Depois do selamento, não assiste, baixa, edita, substitui ou exclui pelo fluxo normal; acompanha metadados do depósito.
- **RN-009:** armazenamento temporário de compras não concluídas por 24 horas; limpeza automática não pode apagar conteúdo vinculado a pagamento confirmado ou em conciliação. Original descartado após processamento bem-sucedido conforme fluxo técnico.
- **RN-010:** somente confirmar selamento após pagamento confirmado e preservação redundante íntegra e protegida. Tratar falhas sem perder arquivos pagos; fluxo exato de conciliação ainda pendente.

## Comercialização
- **RN-011:** pagamento único por vídeo depositado; preço definido pela administração por cápsula (modelo B); PIX e cartão de crédito; sem assinatura. Gateway, checkout, parcelamento, conciliação e reembolso pendentes.
- **RN-012:** destinatário exclusivo é o titular que depositou o conteúdo. Sem transferência ordinária de propriedade ou envio a terceiros.

## Contas
- **RN-013:** cadastro apenas para maiores de 18 anos, com declaração de maioridade; método de verificação e adequação legal pendentes. Restrição ao titular, não necessariamente às pessoas retratadas.
- **RN-014:** nome, 2 a 5 e-mails verificados, um WhatsApp verificado, senha e aceites aplicáveis; sem CPF no cadastro. UUID permanente independente dos contatos. E-mail não associado a múltiplas contas.
- **RN-015:** login por e-mail verificado e senha, sem login social inicial; recuperação por contatos verificados e código de recuperação aleatório protegido por hash, de uso único, com controles adicionais. 2FA opcional para clientes e obrigatório para administração; TOTP é proposta de implementação.
- **RN-016:** alteração de contatos mediante verificação de identidade e do novo contato; preservar mínimo cadastral, notificar contatos anteriores; operações sensíveis requerem validação adicional. Procedimento de perda de todos os fatores a detalhar.
- **RN-017:** comunicação semestral enquanto houver depósitos selados, com revisão de contatos, quantidade de memórias, datas e confirmação de preservação baseada em verificações reais. Falta de resposta não causa perda ou exclusão.
- **RN-018:** exclusão de conta solicitada pelo titular, identidade validada, análise administrativa quando houver depósitos selados ou situações excepcionais; informar consequências. Não permite abertura antecipada ordinária. Direitos legais e retenção obrigatória devem ser respeitados.

## Abertura, recuperação e exclusão
- **RN-019:** abertura automática na data prevista; acesso exclusivo do titular mediante autenticação/autorização; link seguro, não vídeo anexado. Falha de notificação não bloqueia a abertura.
- **RN-020:** reprodução e downloads durante 90 dias após abertura. No encerramento, acesso bloqueado e conteúdo permanece aguardando autorização administrativa de exclusão.
- **RN-021:** prorrogação excepcional de 30 dias autorizada manualmente, com titularidade validada, conteúdo ainda íntegro e disponível e auditoria. Não automática nem garantida; retirar da fila de exclusão durante vigência. Granularidade por depósito é desenho proposto; repetição e marco inicial a definir.
- **RN-022:** conteúdo selado nunca é excluído automaticamente. Administração confirma explicitamente exclusão definitiva após elegibilidade; operações em lote/individuais e reautenticação são desenho de referência. Worker executa após autorização, verifica todas as cópias e registra falhas; não declarar exclusão completa sem confirmação.
- **RN-023:** administração não visualiza nem modifica vídeos no fluxo normal. Exceções legais/segurança exigem procedimento específico auditado; não há autorização genérica de abertura antecipada.

## Comunicações
| Evento | E-mail | WhatsApp |
|---|---|---|
| Verificação cadastral | Sim | Sim |
| Recuperação de senha | Sim | Não |
| Alterações de segurança | Sim | Não |
| Confirmação de pagamento | Sim | Não |
| Confirmação de selamento | Sim | Sim |
| Acompanhamento semestral | Sim | Sim |
| Dia 0 — abertura | Sim | Sim |
| Dia 30 — lembrete | Sim | Não |
| Dia 60 — lembrete | Sim | Não |
| Dia 83 — aviso de 7 dias | Sim | Sim |
| Dia 89 — último aviso | Sim | Sim |

- **RN-024:** e-mail canal principal; WhatsApp nos eventos estratégicos. Monitorar entregas e automatizar tratamento de falhas temporárias; intervenção humana excepcional.
- **RN-025:** intervalos de reenvio, supressão após download e agrupamento por cápsula são propostas pendentes; não confundir transferência registrada com arquivo guardado pelo cliente.

## Privacidade e catálogo
- **RN-026:** não comercializar dados, treinar IA com memórias, realizar publicidade personalizada baseada nos dados ou compartilhar conteúdo publicamente. Terceiros apenas quando necessários ao serviço ou obrigação legal.
- **RN-027:** minimizar dados: não solicitar CPF, endereço, biometria, geolocalização ou dados de cartão no cadastro; provedor financeiro pode exigir dados próprios, a avaliar.
- **RN-028:** direitos de consulta, correção, exportação e exclusão devem ser atendidos por fluxos adequados; análise jurídica necessária para conflitos com selamento e retenção.
- **RN-029:** aprovado exibir quantidade agregada de memórias no catálogo; detalhes visuais e apresentação ficam para Design Studio, sem exposição de identidades/conteúdos.

## Publicação administrativa e ciclo de vida — PD-18

O rascunho exige nome, UUID, autoria e instante da criação. A publicação exige descrição com conteúdo, capa válida e disponível, data futura com prazo civil ainda disponível, preço positivo, moeda, autoria e instante de criação. A primeira publicação é registrada pelo servidor e preservada durante suspensões, retomadas e retorno a rascunho. A moeda fica fixa a partir desse instante. A comercialização real também exige Capsule Key operacional e prontidão homologada.

| Estado | Transições aprovadas |
| --- | --- |
| `draft` | Publicar com checklist completo, autorização, prova de senha e TOTP e versão atual. |
| `published` | Suspender novas participações ou voltar a rascunho sem compromissos. O encerramento futuro conduz a `sales_closed`. |
| `suspended` | Retomar após revalidar o checklist e o prazo ou voltar a rascunho sem compromissos. A suspensão preserva abertura programada e direitos dos titulares. O encerramento futuro conduz a `sales_closed`. |
| `sales_closed` | Abertura automática futura conduz a `opened`. Falhas de notificação não interrompem a abertura. |
| `opened` | Após conclusão de depósitos, prorrogações, retenções e conciliações, o fluxo futuro conduz a `closed`. |
| `closed` | Ciclo concluído. Exclusões seguem procedimento e autorização próprios. |

Suspensão e retorno a rascunho exigem motivo. Alterações administrativas usam autorização explícita, proteção concorrente e auditoria. Nome, descrição, capa e preço para novas compras podem mudar conforme o estado. Data e retorno a rascunho exigem considerar depósitos existentes, pendências e pagamentos em conciliação. O primeiro depósito pago fixa a data e proíbe retorno a rascunho. A exclusão física poderá ser considerada apenas para rascunhos sem depósitos, transações pendentes ou histórico de compromissos, com autorização específica, reautenticação, auditoria e verificação de dependências. [RF012](../rf/RF012.md)
