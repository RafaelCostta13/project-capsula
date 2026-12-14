# Nonces e recuperação após falha

O RF021 implementa uma autoridade PostgreSQL para reservas sintéticas em DEV
e TEST. A unicidade abrange os **bytes da chave** em todos os usos. Vídeos,
mensagens, processos e novas tentativas compartilham o namespace HMAC do
RF020. A autoridade associa essa identidade ao histórico RF019, verifica a
continuidade do segredo de identidade e mantém uma sequência por chave efetiva.

O contador começa em zero e avança uma vez por reserva. O primeiro nonce
termina em `01`. Os inteiros são serializados em exatamente 12 bytes
unsigned big-endian. A transação bloqueia a linha da chave, reserva o próximo
valor e debita simultaneamente a operação e seus blocos. O serviço entrega
os bytes somente após a confirmação do commit. Lacunas são permitidas.

## Política candidata v1

| Limite | Valor |
| --- | ---: |
| Reservas por chave | 67.108.864 (2^26) |
| Blocos de 16 bytes | 35.184.372.088.832 (2^45, 512 TiB) |
| Plaintext por operação sintética | 1 a 1.073.741.824 bytes |
| Nonce, AAD v1 e tag | 12, 55 e 16 bytes |

Cada operação debita `ceil(plaintext/16) + 5` blocos. Quatro blocos
correspondem ao AAD e um aos comprimentos. A maior proporção entre operações
e blocos determina os níveis normal, warning a partir de 70% e critical a
partir de 90%. O estado exhausted indica que o orçamento restante comporta
zero novas reservas. A última operação que couber pode chegar exatamente ao
limite. Uma recusa preserva os totais. Os percentuais inteiros da consulta
são informativos. A aceitação usa somente os limites inteiros reais.

| Cenário | Reservas mínimas | Vídeos (uma cópia) | Blocos dos vídeos | Duas cópias |
| --- | ---: | ---: | ---: | ---: |
| 5 milhões de vídeos e 5 milhões de mensagens | 10.000.000 | 200 TB | 12.500.025.000.000 | 400 TB |
| 10 milhões de vídeos e 10 milhões de mensagens | 20.000.000 | 400 TB | 25.000.050.000.000 | 800 TB |

Um vídeo de 40.000.000 bytes debita 2.500.005 blocos. A tabela exclui o
conteúdo das mensagens, novas tentativas e sobrecarga do storage. A política
comercial futura deve alertar a partir de 70%, restringir novas vendas a
partir de 90% e considerar compromissos assumidos, mensagens e retries.
Esses cenários servem ao dimensionamento e a compra de depósitos
permanece desabilitada.

## Reserva na execução criptográfica

No RF022, a tentativa sintética usa a reserva imediatamente após o commit, com o tamanho exato reservado.
Falha, timeout de commit, cancelamento ou queda de processo deixam a tentativa
incerta ou consumida. Descarte o valor e, após reconciliar a autoridade,
reserve outro nonce caso volte a cifrar. A reserva em memória deve ser
descartada ao suspender a infraestrutura. A fila transportará apenas a
referência da tarefa, sem o nonce retornado.

Transferir, replicar, ler, restaurar o mesmo envelope ou conferir seu digest
preserva os bytes e consome zero novas reservas. Se a gravação ficar incerta,
reconcilie o resultado antes de publicar outra versão. Uma nova execução
de AES-GCM sempre exige uma nova reserva.

A produção depende da análise de volume autenticado, tentativas inválidas,
risco agregado, duração da chave, durabilidade física e fencing. A
continuidade precisa de prova conjunta do estado histórico em toda retomada.
[SP 800-38D](https://csrc.nist.gov/pubs/sp/800/38/d/final) · [Procedimento DEV](../operations/NONCE_AUTHORITY_DEV.md)
