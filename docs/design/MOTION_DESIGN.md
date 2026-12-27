# Projeto Cápsula — Motion Design v1.0

**27/12/2026 | Base conceitual aprovada; ajustar durante implementação.**

## Princípios
Fluidez e continuidade, sem ornamentos que distraiam. Toda animação tem objetivo; não atrasar tarefas, não criar falso progresso nem bloquear leitura. Primazia de CSS/Tailwind e Vue Transition/TransitionGroup; nenhuma biblioteca adicional por padrão. Preferir opacity/transform, evitar animações de layout caras/excessivas, respeitar dispositivos modestos.

| Duração referência | Tailwind | Aplicação |
|---:|---|---|
| 75ms | duration-75 | feedback imediato |
| 150ms | duration-150 | cor de botão/link, dropdown |
| 200ms | duration-200 | campos, modal, toast |
| 300ms | duration-300 | drawer, sidebar, menus |
| 500ms | duration-500 | transição especial |
| 700ms | duration-700 | experiência emocional |
| 1000ms | duration-1000 | abertura/selamento como teto inicial de efeito simples |

Usar transition-colors/opacity/transform, ease-out para entrada, ease-in-out para transição; animate-spin/pulse nativos apenas quando úteis. Não aplicar transition-all indiscriminadamente. Ver documentação da versão instalada.

## Web: momentos especiais
- Selamento: ondulações temporais convergem e estado de confirmação aparece. Iniciar somente após confirmação real de pagamento + preservação + selo pelo backend.
- Passagem do tempo: contagem legível, baseada em dados de servidor; ondulações sutis opcionais, sem animação contínua obrigatória.
- Abertura: expansão ou dissolução discreta com destaque emocional, somente quando API permite acesso. Exibir player e ações sem exigir que a animação termine.
- Processamento: progresso mensurável; indeterminado quando necessário. Uma animação não confirma conclusão.
- Não usar animação para simular reversão de ações irreversíveis.

## Admin
Transições funcionais de 150–300ms (sidebar 300, dropdown 150, modal 200, drawer 300, toast 200). Sem animação decorativa em tabelas, métricas ou status de infraestrutura. Skeleton com pulse e spinner com spin apenas se apropriado; texto de estado permanece.

## Acessibilidade
motion-reduce:animate-none e motion-reduce:transition-none; permitir visual estático equivalente, sem perda de mensagem/ação. Respeitar preferência do sistema e desativar flashes ou movimentos intrusivos. Foco e notificações não dependem da animação. Não reproduzir sons automáticos; áudio não faz parte da identidade desta versão.

Aceite: revisar duração, performance, teclado, foco e movimento reduzido nos dois temas e dispositivos. Exemplos de motion apresentados no chat são referência; o protótipo não implementa necessariamente todos os efeitos.
