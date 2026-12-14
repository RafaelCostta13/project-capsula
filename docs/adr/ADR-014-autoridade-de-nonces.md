# ADR-014 — Autoridade PostgreSQL independente para nonces

O RF021 usa uma instância PostgreSQL separada do domínio de restauração do
banco primário. A mesma aplicação Rails acessa a instância com uma conexão
dedicada. O banco arbitra por linha as reservas concorrentes de uma mesma
chave efetiva, debita o orçamento junto ao contador e fornece uma projeção
de leitura por função com privilégios mínimos.

A instância tem volume, rede, credenciais e migrations próprios. As regras
de escrita ficam em funções PostgreSQL. O PostgreSQL existente atende aos
requisitos, portanto Redis e um microsserviço independente ficam fora do
desenho. Em DEV e TEST há uma única autoridade por ambiente com retomada
explícita. A validação contra retrocesso combina reconciliação histórica,
checkpoint externo e exclusão operacional de escritores. Reinício do
PostgreSQL fecha a autorização de escrita até a retomada.

O RF021 implementa contadores e orçamento sintéticos. A confirmação inicial
da Capsule Key, o fencing da cifra e a homologação de produção seguem como
condições para uso real. [Procedimento](../operations/NONCE_AUTHORITY_DEV.md)
