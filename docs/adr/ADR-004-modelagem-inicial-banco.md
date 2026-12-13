# ADR-004 — Modelagem inicial do banco de dados

**Estado** Implementado no RF004.

As identidades de clientes e administradores pertencem a tabelas independentes. Contatos ficam em relações próprias, o que permite verificação progressiva e integridade por foreign keys. A cápsula coletiva mantém o criador administrativo obrigatório e a data comercial em `Date`. Essa escolha conserva a data civil até a definição de um instante UTC de abertura.

As cinco entidades usam UUID v4 gerado no PostgreSQL, com CHECK da versão e variante e atributo de identidade somente leitura nos models persistidos. A estratégia funciona em processos Rails independentes. O uso de identificador próprio conserva a identidade em alterações cadastrais e preserva compatibilidade com as referências criptográficas futuras.

O modelo usa endereços de e-mail ASCII canônicos em minúsculas, com normalização Active Record na escrita e nas consultas por atributo. CHECK rejeita valores fora do perfil em SQL direto e índices únicos no PostgreSQL arbitraram a corrida entre sessões. Contas administrativas e de clientes possuem namespaces de unicidade próprios. O WhatsApp tem cardinalidade de até um registro por conta e validação estrutural de número internacional.

Foram consideradas a identidade pública com flag administrativa, contatos como campos ou JSONB, e unicidade por validação local ou por tipo textual insensível à caixa. A identidade separada e as relações normalizadas permitem restrições próprias por domínio. A forma canônica com índice único resolve a disputa no banco e evita extensão adicional. Restrições de exclusão preservam linhas dependentes. Operações privilegiadas no banco e políticas jurídicas de retenção exigem controles próprios.

O RF004 entrega fundações estruturais. Cadastro, autenticação, publicação, preço, transições e proteção da data após o primeiro depósito pago serão definidos nos RFs dependentes. Depósitos, criptografia, armazenamento, pagamentos, notificações e auditoria constam apenas no modelo conceitual desta entrega. [Esquema](../database/SCHEMA.md) · [Modelo conceitual](../database/DATA_MODEL.md)
