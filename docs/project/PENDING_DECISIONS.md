# Projeto Cápsula — Pendências e validações

**Versão:** 1.0 | **Data:** 06/12/2026

Nenhum item desta lista deve ser tratado como requisito final sem aprovação. Propostas anteriores são referências de avaliação. Prioridades indicam dependências, não prazos.

| ID | Tema | Decisão/validação necessária | Momento |
|---|---|---|---|
| PD-01 | Storage produção | Provedores frios, quantidade de cópias, localização, custos, recuperação, imutabilidade e migração. Avaliar recursos nativos de verificação e recuperação entre storages. [RT-052](TECHNICAL_REVIEW_BACKLOG.md#rt-052--estratégia-de-integridade-em-larga-escala) | Pesquisa paralela / F07 |
| PD-02 | Pagamentos | Gateway, condições comerciais, checkout, parcelamento, conciliação, webhooks, idempotência, simulador, disputas e pagamentos tardios | Pesquisa paralela / F07 |
| PD-03 | Reembolsos | Cancelamentos, estornos, direitos do consumidor e tratamento de chargebacks sem exclusão automática | Antes de integração/lançamento |
| PD-04 | Comunicação | Fornecedores de e-mail/WhatsApp, consentimentos, custos, templates, reenvios e falhas permanentes | F07 |
| PD-05 | Finanças | Precificação, reserva, taxas, impostos, sustentabilidade e custos por período | Chat financeiro após pesquisa |
| PD-06 | Continuidade | Sucessão, incapacidade, encerramento e contingências | Antes do lançamento |
| PD-07 | Jurídico/LGPD | Termos, privacidade, retenção, direitos, menores, incidentes, hipóteses excepcionais de acesso/exclusão | Antes do lançamento |
| PD-08 | Chaves | Cofre operacional, transporte seguro, quantidade/local das cópias físicas MASTER, rotação e resposta a vazamentos | F01 / F03 |
| PD-09 | Contrato criptográfico | Codificação HKDF, salt/contexto, versão, formato de envelope, AAD, nonce único, limites AES-GCM, testes e recuperação | F01 / F03 |
| PD-10 | Vídeos | WebCodecs vs FFmpeg.wasm, parâmetros finais, tamanho máximo original, codecs, resolução, bitrate e desempenho | F02 |
| PD-11 | Backup | Ferramenta, armazenamento externo, retenção, RPO/RTO, frequência de restauração e política de backups excluídos | F03 / F09 |
| PD-12 | Infraestrutura | VPS, redes, VPN, distribuição dos processos, firewall, credenciais, dimensionamento e STAGING | F03 / F09 |
| PD-13 | Operações | Frequências definitivas de integridade, priorização, recuperação fria antecipada, retries, alertas, métricas, retenção e gestão de incidentes. Avaliar verificação integral, amostragem e estratégias híbridas e definir a proteção contra habilitação automática da configuração de DEV em produção. [Política DEV do RF024](../operations/ENCRYPTED_INTEGRITY_DEV.md) · [RT-052](TECHNICAL_REVIEW_BACKLOG.md#rt-052--estratégia-de-integridade-em-larga-escala) | F03 / F05 / F07 |
| PD-14 | Abertura | Ratificar meia-noite America/Sao_Paulo, horário de corte do penúltimo dia, política de pagamentos em trânsito | F03 |
| PD-15 | Prorrogação/exclusão | Marco dos 30 dias adicionais, repetição, granularidade, autorização em lote, reautenticação, auditoria e compatibilidade legal | F03 / F05 |
| PD-16 | Conta | Recuperação sem contatos, proteção do código, TOTP, sessões, verificação de idade e alterações sensíveis | F03 |
| PD-17 | Notificações | Agrupar múltiplos depósitos, eventual supressão de lembretes após download, intervalos de reenvio, envio a todos os e-mails verificados | F03 / F07 |
| PD-19 | Design | Catálogo, identidade, experiência emocional, detalhes dos indicadores públicos | F04 |
| PD-20 | Engenharia | Versões exatas, ferramentas de teste, empacotamento offline, contratos e estrutura detalhada de cada repositório | Por fase |
| PD-21 | Disaster Recovery Kit | Definir kit, instruções offline e comprovação de recuperação, incluindo parâmetros históricos, backups autenticados, continuidade da autoridade de nonces e restauração dos storages | Antes de uso de memórias reais |

## Decisões aprovadas

**PD-18 — Publicação e ciclo de vida.** O RF012 aprova campos e checklist, estados e transições, regras de edição e exclusão, concorrência e independência entre publicação administrativa e prontidão comercial. DEV/test implementa `draft`, `published` e `suspended`. Encerramento de vendas, abertura e fechamento, verificações de compromissos reais e exclusão física são implementações pendentes. PD-14 continua aberta para o horário de corte, instante de abertura e pagamentos em trânsito. [Regras](BUSINESS_RULES.md) · [ADR](../adr/ADR-011-publicacao-e-capas.md)

## Propostas numéricas ainda não ratificadas
- Vídeo original até 500 MB, saída MP4/H.264/AAC, 1080p, 30 FPS, áudio 128 kbps, bitrate de vídeo aproximadamente 4,5 Mbps, máximo final 40 MB; testar no Video Lab. Duração 60 s aprovada; 30–40 MB é meta.
- Backup diário/weekly/mensal com retenções 30 dias/12 semanas/12 meses e restauração mensal: não aprovados; somente backup diário, PITR, externo, criptografado e teste de restauração são base inicial.
- Retries de comunicação em 15 min, 1 h, 6 h, 24 h: proposta.
- Preparação de abertura D−30/D−7/D−1: proposta; considerar depósitos até o corte e latência real do fornecedor.
- Duas cópias físicas da MASTER em locais distintos: recomendação, não decisão confirmada.
- Três cópias de vídeo em dois provedores: proposta anterior não aprovada para PROD; duas instâncias SeaweedFS aprovadas para DEV.

## Riscos a validar antes da comercialização
Chave MASTER comprometida afeta todas as cápsulas; chave operacional afeta sua cápsula inteira; administrador único é risco de continuidade; dois storages locais não são backup físico; restauração fria pode atrasar abertura; autorização manual de exclusão pode acumular custos e conflitar com prazos legais; pagamentos únicos assumem obrigações futuras. Não comercializar enquanto controles, custos e procedimentos críticos não estiverem validados.

## Nota de consolidação
Esta base distingue aprovações explícitas de detalhes sugeridos pelo assistente. Em particular, não fixa fornecedor, preço, retenção de backup, limite máximo de anos, parâmetros finais de compressão ou garantia absoluta de inviolabilidade. Não houve implementação nem auditoria técnica nesta etapa.
