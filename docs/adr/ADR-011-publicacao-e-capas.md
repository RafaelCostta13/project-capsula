# ADR-011 — Publicação administrativa e capas

O armazenamento e a entrega de capas descritos neste ADR registram a fase original. A manutenção posterior adotou volumes dedicados e distribuição estática. [Operação atual](../operations/CATALOG_DEV.md)

**Estado** Aprovado pelo RF012 para DEV/test. As dependências comerciais e os automatismos permanecem em entregas futuras.

O ciclo de vida da cápsula coletiva é independente do ciclo de cada depósito. O schema admite `draft`, `published` e `suspended`. O contrato futuro prevê `sales_closed`, `opened` e `closed`. O fechamento exige conclusão dos compromissos e ciclos de retenção e nunca autoriza exclusão automática. A última data civil de participação é a abertura menos dois dias no calendário de America/Sao_Paulo.

`capsule_publications` mantém um registro de primeira publicação por cápsula com grants de leitura e inserção. A FK composta prende a moeda à cápsula mesmo após voltar a rascunho. A combinação de autorização, bloqueio da linha, versão otimista, prova de finalidade e auditoria em PostgreSQL protege mutações concorrentes. A edição genérica tem uma lista fechada de campos. Retorno a rascunho e alteração de abertura passam por uma guarda de DEV/test vinculada ao schema do RF012, que exige revisão quando o schema avançar. Na integração comercial, confirmação de pagamento e edição deverão adquirir o mesmo lock da cápsula antes de consultar compromissos e verificar depósitos, transações pendentes e conciliações. A primeira confirmação bloqueará a data permanentemente.

Capas são validadas e normalizadas como WebP estático pelo ImageMagick oficial 7.1.2-37 com SHA-256 fixado, sob limites de tipo, tamanho, dimensões, memória, CPU, disco e tempo. A política permite somente os codificadores de imagem autorizados e bloqueia delegates. [Política de segurança do ImageMagick](https://imagemagick.org/security-policy/)

O primário DEV mantém bucket de capas próprio e credenciais separadas por escopo. Cada escrita usa chave de objeto nova derivada da cápsula e do UUID do registro de capa. Um registro `pending` existe antes do PUT e cobre resultados incertos. Depois de verificar a integridade, a troca de referência, aposentadoria da capa antiga e auditoria são confirmadas na mesma transação do banco. Registros `pending` e `retired` permitem reconciliar objetos antigos ou incertos. A aplicação desassocia capas de rascunho e guarda os objetos para limpeza controlada. [Credenciais por bucket do SeaweedFS](https://github.com/seaweedfs/seaweedfs/wiki/S3-Credentials)

`published` é estado administrativo. Comercialização requer chave operacional validada, prazo disponível, storage redundante, vídeo, criptografia, pagamentos, banco e workers, recuperação, segurança e autorização operacional e jurídica de lançamento. Disponibilidade comercial permanece desabilitada neste perfil. [Plano de homologação](../project/HOMOLOGATION_PLAN.md)
