{# ============================================================
   MODEL: stg_pn_ket_thuc_ra_train
   LAYER: staging
   CATEGORY: general
   
   Purpose: Staging model for PN_KET_THUC_RA_TRAIS (Prisoner Release)
   
   **Chức năng:**
   - Lấy thông tin ngày ra trại (lấy record mới nhất)
   
   **Dependencies:**
   - Source: qlpn_source.PN_KET_THUC_RA_TRAIS
   ============================================================ #}

{{
    config(
        alias='STG_PN_KET_THUC_RA_TRAIN_DBT',
        materialized='view',
        tags=['staging', 'tinh_ngay_het_an_general', 'release'],
        meta={
            'owner': 'Reporting Team',
            'category': 'tinh_ngay_het_an_general',
            'source_table': 'PN_KET_THUC_RA_TRAIS'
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
        KTRT_NGAY_THA,
        CREATION_TIME,
        ROW_NUMBER() OVER (
            PARTITION BY KTRT_PN_LAI_LICH_ID 
            ORDER BY CREATION_TIME DESC
        ) AS rn
    FROM source_data
)

SELECT
    pham_nhan_id,
    KTRT_NGAY_THA AS ngay_ra_trai,
    CREATION_TIME
FROM ranked
WHERE rn = 1
