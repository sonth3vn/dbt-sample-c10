{# ============================================================
   MODEL: stg_pn_ket_thuc_ra_train_chuan
   LAYER: staging
   CATEGORY: chuan
   
   Purpose: Staging model for PN_KET_THUC_RA_TRAIS (Prisoner Release)
   
   **Chức năng:**
   - Lấy thông tin ngày ra trại (lấy record mới nhất)
   
   **Dependencies:**
   - Source: qlpn_source.PN_KET_THUC_RA_TRAIS
   ============================================================ #}

{{
    config(
        alias='STG_PN_KET_THUC_RA_TRAIN_CHUAN_DBT',
        materialized='view',
        tags=['staging', 'tinh_ngay_het_an_chuan', 'release'],
        meta={
            'owner': 'Reporting Team',
            'category': 'tinh_ngay_het_an_chuan',
            'source_table': 'PN_KET_THUC_RA_TRAIS',
            'variant': 'chuan'
        }
    )
}}

WITH source_data AS (
    SELECT
        ID,
        KTRT_PN_LAI_LICH_ID,
        KTRT_NGAY_THA,
        CREATION_TIME,
        IS_DELETED
    FROM {{ source('qlpn_source', 'PN_KET_THUC_RA_TRAIS') }}
    WHERE IS_DELETED = 0
      AND KTRT_NGAY_THA IS NOT NULL
),

ranked AS (
    SELECT
        KTRT_PN_LAI_LICH_ID AS pham_nhan_id,
        KTRT_NGAY_THA AS ngay_tha,
        TO_NUMBER(TO_CHAR(CAST(KTRT_NGAY_THA AS DATE), 'YYYYMMDD')) AS ngay_tha_112,
        CREATION_TIME,
        ROW_NUMBER() OVER (
            PARTITION BY KTRT_PN_LAI_LICH_ID 
            ORDER BY CREATION_TIME DESC
        ) AS rn
    FROM source_data
)

SELECT
    pham_nhan_id,
    ngay_tha,
    ngay_tha_112,
    CREATION_TIME
FROM ranked
WHERE rn = 1
