---
name: crypto-integration
description: Protege a compatibilidade criptográfica Python/Ruby da Capsule API em alterações envolvendo parâmetros de cápsulas, chaves, AES-GCM, AAD, envelopes, nonces, integridade ou recuperação.
---
# Integração criptográfica

## Fontes e limites
Comece por `docs/crypto/CAPSULE_API_INTEGRATION.md`. Leia apenas os contratos específicos necessários. As fixtures em `tests/fixtures/` e verificadores em `tests/interop/` são material público sintético herdado do Key Manager; não são código operacional Rails. O perfil v1 foi verificado em desenvolvimento, não homologado para produção.

## Procedimento
1. Preserve UUID v4 canônico, salt original, ambiente, master_id, versões e geração; não regenere parâmetros históricos. Respeite o JSON RF008 fechado.
2. Nunca receba MASTER operacional na plataforma. Teste HKDF apenas com fixtures públicas; a API recebe a Capsule Key pelo procedimento a aprovar. Não invente cofre, transporte ou rotação.
3. Preserve layout v1: AAD de 55 bytes, nonce de 12, tag de 16, digest SHA-256 do envelope inteiro. Use identidade esperada independente do cabeçalho recebido; valide tamanho, versões, digest e autenticação antes de liberar conteúdo.
4. Não implante cifra operacional sem estratégia de nonce e orçamento aprovados. Unicidade por bytes da chave, abrangendo workers, mensagens, vídeos e retries; nunca reiniciar contador após rollback sem prova de segurança. Replicação copia o mesmo envelope, não recifra.
5. Execute os vetores RF002/RF007/RF010 pertinentes e testes Rails próprios: adulteração, truncamento, chave errada, troca de objeto, digest divergente e ausência de plaintext parcial. Teste associação RF008. Quando o RF tratar nonces, inclua concorrência, falhas e restauração conforme estratégia aprovada.
6. Não altere fixtures esperadas para fazer testes passarem. Mudanças de contrato exigem decisão explícita, ADR, versão e compatibilidade histórica.

## Saídas
Atualize documentação técnica afetada e relatório RF; registre versões das bibliotecas, comandos, resultados e limites. Não marque PD-08, PD-09 ou PD-21 como resolvidas por teste sintético. Não exponha chaves ou conteúdo privado.
