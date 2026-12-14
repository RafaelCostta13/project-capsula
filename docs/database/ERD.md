# Diagramas de dados

## Modelo físico dos domínios de clientes e cápsulas

O diagrama usa as cardinalidades garantidas pelo banco. Os detalhes de colunas, constraints e tabelas técnicas estão no [catálogo físico](SCHEMA.md).

```mermaid
erDiagram
    users ||--o{ user_emails : possui
    users ||--o| user_phones : possui
    admin_users ||--o{ capsules : cria
    users ||--o{ deposits : possui
    capsules ||--o{ deposits : recebe
    deposits ||--o| deposit_videos : referencia
    deposit_videos ||--o| deposit_video_processings : processamento
    capsules ||--o| capsule_publications : registra_primeira_publicacao
    capsules ||--o| capsule_key_parameters : preserva_parametros_criptograficos
    capsules ||--o{ capsule_covers : historico_de_capas
    capsule_covers |o--o| capsules : capa_vigente
    admin_users |o--o{ admin_audit_events : atribui
    users ||--o{ user_sessions : autentica
    users ||--o{ registration_sessions : acompanha_cadastro
    users ||--o{ contact_verification_challenges : solicita
    users |o--o{ password_recovery_requests : vincula
    users ||--o{ personal_recovery_codes : possui
    users ||--o{ customer_mfa_credentials : possui
    users ||--o{ customer_mfa_contexts : inicia
    customer_mfa_credentials |o--o{ customer_mfa_contexts : autoriza
    customer_mfa_credentials ||--o{ customer_mfa_recovery_codes : vincula
    user_emails ||--o{ customer_mfa_notifications : recebe
    password_recovery_requests |o--o{ contact_verification_challenges : comprova
    password_recovery_requests ||--o{ password_recovery_notifications : notifica
    user_emails ||--o{ password_recovery_notifications : recebe
    user_emails |o--o{ password_recovery_requests : ancora
    user_emails |o--o{ contact_verification_challenges : recebe
    user_phones |o--o{ contact_verification_challenges : recebe
    admin_users ||--o{ admin_sessions : autentica

    users {
        uuid id PK
        varchar name
        timestamp adult_declared_at
        varchar registration_status
        timestamp registration_started_at
        timestamp registration_completed_at
        bigint registration_version
        varchar password_digest
    }
    user_emails {
        uuid id PK
        uuid user_id FK
        varchar email UK
        timestamp verified_at
    }
    user_phones {
        uuid id PK
        uuid user_id FK,UK
        varchar phone_number
        timestamp verified_at
    }
    contact_verification_challenges {
        uuid id PK
        uuid user_id FK
        uuid user_email_id FK
        uuid user_phone_id FK
        uuid recovery_request_id FK
        bigint contact_version
        varchar channel
        varchar purpose
        timestamp expires_at
        timestamp consumed_at
        timestamp revoked_at
    }
    password_recovery_requests {
        uuid id PK
        uuid user_id FK
        uuid anchor_email_id FK
        varchar kind
        timestamp expires_at
        timestamp completed_at
        timestamp revoked_at
    }
    personal_recovery_codes {
        uuid id PK
        uuid user_id FK
        varchar code_digest
        timestamp consumed_at
        timestamp revoked_at
    }
    password_recovery_notifications {
        uuid id PK
        uuid recovery_request_id FK
        uuid user_id FK
        uuid user_email_id FK
        timestamp delivered_at
    }
    admin_users {
        uuid id PK
        varchar name
        varchar email UK
        varchar password_digest
        varchar role
    }
    user_sessions {
        uuid id PK
        uuid user_id FK
        varchar token_digest UK
        varchar csrf_token_digest
        timestamp expires_at
        timestamp revoked_at
    }
    registration_sessions {
        uuid id PK
        uuid user_id FK
        varchar token_digest UK
        varchar csrf_token_digest
        timestamp expires_at
        timestamp revoked_at
    }
    admin_sessions {
        uuid id PK
        uuid admin_user_id FK
        varchar token_digest UK
        timestamp mfa_verified_at
    }
    authentication_rate_limits {
        uuid id PK
        varchar scope
        varchar subject_digest
        timestamp window_started_at
        timestamp window_ends_at
    }
    capsules {
        uuid id PK
        uuid created_by_admin_id FK
        varchar name
        text description
        date opening_date
        bigint price_cents
        varchar currency
        varchar state
        bigint lock_version
        uuid cover_id FK
    }
    deposits {
        uuid id PK
        uuid user_id FK
        uuid capsule_id FK
        varchar title
        varchar status
        timestamp created_at
        timestamp updated_at
    }
    deposit_videos {
        uuid id PK
        uuid deposit_id FK, UK
        varchar storage_key UK
        bigint byte_size
        varchar content_type
        varchar status
        timestamp uploaded_at
        timestamp expires_at
        timestamp created_at
        timestamp updated_at
    }
    deposit_video_processings {
        uuid id PK
        uuid deposit_video_id FK,UK
        string video_profile
        string operation
        string status
        string output_storage_key UK
        string processing_job_id
        integer attempt_count
        datetime requested_at
    }

    capsule_publications {
        uuid capsule_id PK, FK
        timestamp published_at
        varchar currency FK
    }
    capsule_covers {
        uuid id PK
        uuid capsule_id FK
        integer width
        integer height
    }
    admin_audit_events {
        uuid id PK
        uuid admin_user_id FK
        varchar resource_kind
        uuid resource_id
        uuid correlation_id
        varchar action
        timestamp created_at
        jsonb field_changes
    }
```

O diagrama inclui o registro de auditoria como associação opcional ao administrador. O UUID de recurso pode referenciar uma cápsula de forma lógica. Contadores de rate limiting têm chave composta própria, sem FK para uma identidade.

## Modelo conceitual futuro

O diagrama apresenta relações de domínio previstas, sem atribuir cardinalidades em aberto ou representar novas tabelas já existentes. [Modelo conceitual](DATA_MODEL.md)

```mermaid
flowchart TD
    Cliente["Identidade de cliente e contatos"]
    Identidade["Credenciais, sessões, verificações e recuperação"]
    Admin["Identidade administrativa"]
    Permissao["Permissões e operações sensíveis"]
    Capsula["Cápsula coletiva, catálogo e publicação"]
    Deposito["Depósito, titularidade e acesso"]
    Cripto["Parâmetros públicos e geração histórica"]
    Objeto["Objeto lógico e integridade"]
    Replica["Réplica física e recuperação"]
    Pagamento["Preço contratado, pagamento e conciliação"]
    Comunicacao["Notificações e tentativas"]
    Preservacao["Preservação, abertura e autorizações"]
    Auditoria["Eventos auditáveis e incidentes"]

    Cliente --- Identidade
    Cliente --> Deposito
    Admin --- Permissao
    Admin --> Capsula
    Capsula --> Deposito
    Capsula --- Cripto
    Deposito --- Pagamento
    Deposito --- Objeto
    Deposito --- Preservacao
    Objeto --- Cripto
    Objeto --> Replica
    Replica --- Preservacao
    Preservacao --- Comunicacao
    Cliente --- Comunicacao
    Permissao --- Auditoria
    Preservacao --- Auditoria
```

## Aprovação de vídeo temporário

```mermaid
erDiagram
    DEPOSIT_VIDEOS ||--o| DEPOSIT_VIDEO_APPROVALS : "aprovação vigente"
    DEPOSIT_VIDEO_PROCESSINGS o|--o| DEPOSIT_VIDEO_APPROVALS : "resultado exato"
```

A referência ao processamento é composta por vídeo, entidade de processamento e versão do resultado. Os três valores devem corresponder à mesma linha processada.

## Custódia RF020

```mermaid
erDiagram
    CAPSULES ||--o| CAPSULE_KEY_PARAMETERS : define
    CAPSULE_KEY_PARAMETERS ||--o| CAPSULE_OPERATIONAL_KEYS : vincula
```

`capsule_key_custody_states` contém a linha única de continuidade do cofre.
