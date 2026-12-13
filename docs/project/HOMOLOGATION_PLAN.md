# Plano de homologação do Projeto Cápsula

O RF012 aprovou três níveis de validação. Cada RF comprova as garantias alteradas, a homologação progressiva reúne evidências por domínio e a fase F08 valida a plataforma integrada antes do lançamento. O roadmap oficial continua sendo a referência para integração e produção.

## Ambientes e critérios

| Ambiente | Finalidade |
| --- | --- |
| DEV | Implementação, dados sintéticos, verificações locais e integrações simuladas ou isoladas. |
| STAGING | Homologação integrada em arquitetura representativa, com dados sintéticos, sandboxes, ensaios de segurança, recuperação e desempenho. |
| PROD | Operação real com autorização explícita de implantação e somente versões aprovadas. |

Bancos, credenciais, storages e chaves são independentes entre ambientes. A infraestrutura definitiva de STAGING e PROD permanece na PD-12. Uma evidência só vale para a garantia, a versão e o ambiente registrados. Mudanças relevantes reabrem o escopo afetado e exigem nova validação. A regressão abrangente ocorre quando as mudanças atravessam os domínios ou no marco F08.

## Marcos

O responsável pelo projeto aprova o escopo de cada marco e registra o aceite. Registre a versão ou commit, o ambiente, os comandos e resultados, as evidências, as pendências e os riscos. Estados do registro são **Não iniciado**, **Validação parcial em DEV**, **Em homologação**, **Homologado para o escopo definido** e **Reaberto por alteração relevante**.

| Marco | Escopo e condição de conclusão | Versão e evidência DEV | Pendências e risco | Situação |
| --- | --- | --- | --- | --- |
| H01 Fundação | Infraestrutura, banco, storage, recuperação e escalabilidade validados na configuração homologada. | RF001 a RF004. Compose, integração PostgreSQL e SeaweedFS e ensaios de falha e réplicas. [RF001](../rf/RF001.md) · [RF003](../rf/RF003.md) · [RF004](../rf/RF004.md) | Infraestrutura representativa, perda de serviço, restauração e capacidade. | Validação parcial em DEV |
| H02 Identidade e segurança | Cadastro, autenticação, recuperação, MFA, continuidade e isolamento verificados nos ambientes definidos. | RF005 a RF010. Regressão de autenticação, MFA e recuperação, ensaios de papéis PostgreSQL e processos separados. [RF009](../rf/RF009.md) · [RF010](../rf/RF010.md) | VPN, rotação, recuperação real de perda total dos fatores e chaves e continuidade. | Validação parcial em DEV |
| H03 Cápsulas | Cadastro, capa, publicação, catálogo, estados aplicáveis e concorrência homologados com dependências disponíveis. | RF011 a RF013 em DEV/test, com catálogo anônimo, leitura S3 restrita e resultados nos relatórios. [RF011](../rf/RF011.md) · [RF012](../rf/RF012.md) · [RF013](../rf/RF013.md) | Estados futuros, integração com compromissos e contagem agregada, consumidor monetário, proteção de borda e disponibilidade de capas. | Validação parcial em DEV |
| H04 Mídia | Verificar upload, processamento, validação, aprovação e limites de recursos com a estratégia homologada. | — | Perfil de mídia, desempenho e segurança do processamento. | Não iniciado |
| H05 Pagamentos | Validar a integração financeira em sandbox, incluindo idempotência, conciliação, falhas e contestação. | — | Provedor, contrato monetário e coordenação do primeiro pagamento. | Não iniciado |
| H06 Preservação | Validar interoperabilidade, integridade, redundância, custódia e recuperabilidade dos objetos selados. | — | Ensaio de restauração, chaves operacionais, unicidade de nonces e isolamento. | Não iniciado |
| H07 Abertura | Verificar liberação temporal, titularidade, integridade, janelas de acesso e encerramento. | — | PD-14, prorrogação, retenção e exclusão autorizada. | Não iniciado |
| H08 Plataforma completa | Fechar a homologação F08 integrada, segurança, capacidade e recuperação, com aceite explícito. | — | Dependências dos demais marcos e condições de lançamento. | Não iniciado |

## F08 antes do lançamento

Execute jornadas completas e ensaios reais de segurança de identidade e autorização, isolamento administrativo, grants PostgreSQL, privacidade, dependências e imagens. Valide integrações externas, concorrência financeira, criptografia e interoperabilidade, integridade e redundância, abertura temporal e exclusão verificável. Meça processamento simultâneo, picos de abertura e capacidade. Exercite monitoramento e resposta a falhas.

Comprove backup e restauração com PostgreSQL e PITR, recomposição de papéis, perda de storage e VPS, perda de chaves TOTP, recuperação das Capsule Keys e reconstrução da infraestrutura. Preserve a unicidade de nonces e mantenha a MASTER offline durante os ensaios. A autorização de lançamento inclui jurídico, finanças e infraestrutura. Resultados de monitoramento ajudam a avaliar disponibilidade corrente. Evidências de homologação são registradas separadamente. [Roadmap](ROADMAP.md) · [Backlog técnico](TECHNICAL_REVIEW_BACKLOG.md)
