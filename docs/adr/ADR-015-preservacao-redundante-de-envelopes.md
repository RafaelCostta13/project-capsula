# ADR-015 — Preservação redundante de envelopes

**Estado** · Implementada para ensaios sintéticos em DEV e TEST pelo RF023.

O RF022 entrega um artefato temporário com o envelope v1 e seu SHA-256. O perfil criptográfico registra a tentativa, a revisão e os dois destinos em uma transação PostgreSQL antes de gravar o envelope completo no SeaweedFS primário. O worker de replicação lê os bytes do primário em um arquivo temporário anônimo, valida o tamanho e o SHA-256 e envia esse mesmo arquivo ao secundário. Cada cópia é verificada com uma leitura integral após o PUT. Os jobs transportam somente o UUID do envelope. Uma reserva de nonce é consumida na produção de cada envelope. Transferências e reconciliações trabalham com os bytes já produzidos.

Cada PUT recebe um UUID de transferência persistido antes da gravação. A chave S3 inclui cápsula, depósito, revisão, tentativa e transferência. O cliente envia a condição `If-None-Match: *`. O catálogo seleciona de forma imutável um candidato verificado por destino e mantém os candidatos incertos disponíveis para leitura e reconciliação. A lease PostgreSQL expira em dez minutos. O token da execução impede que um executor tardio confirme um resultado. As operações S3 ocorrem fora das transações.

A confirmação trava cápsula, depósito, vídeo, processamento e aprovação no PostgreSQL e compara o vínculo histórico RF018 à revisão elegível. Índices parciais permitem uma seleção por depósito para vídeo e uma por UUID de revisão para mensagem sintética. O RF023 preserva o conteúdo aprovado e o estado comercial de origem.

O perfil `worker-storage` usa um papel PostgreSQL próprio e duas identidades S3 segregadas. Políticas privadas do SeaweedFS concedem aos escritores sintéticos somente a operação de objeto necessária à gravação, além de leitura no namespace reservado. A redundância é lógica, com dois volumes no mesmo ambiente. Proteção física, capacidade, política de limpeza e homologação de produção seguem em PD-01 e RT-048.

[Guia operacional](../operations/ENCRYPTED_STORAGE_DEV.md) · [Relatório RF023](../rf/RF023.md)
