{# ============================================================
   MODEL: stg_pn_thi_hanh_an_chuan
   LAYER: staging
   CATEGORY: chuan
   
   Purpose: Staging model for CHUAN - uses THA_AN_PHAT field
   
   **Chức năng:**
   - Đọc dữ liệu từ source table
   - Parse text án phạt (THA_AN_PHAT) thành số
   - Parse thời gian tạm giam/giữ/ở trước
   
   **Dependencies:**
   - Source: qlpn_source.PN_THI_HANH_AN
   
   **Khác biệt với GENERAL:**
   - Uses THA_AN_PHAT thay vì THA_AN_PHAT_GOC
   - Không có Trốn/TĐC/Hoãn adjustments
   
   **Upstream SP:** SP_TINH_NGAY_HET_AN_CHUAN
   ============================================================ #}

{{
    config(
        alias='STG_PN_THI_HANH_AN_CHUAN_DBT',
        materialized='view',
        tags=['staging', 'tinh_ngay_het_an_chuan', 'source'],
        meta={
            'owner': 'Reporting Team',
            'category': 'tinh_ngay_het_an_chuan',
            'source_table': 'PN_THI_HANH_AN',
            'variant': 'chuan'
        }
    )
}}

WITH source_data AS (
    SELECT
        ID,
        THA_PNLAI_LICH_ID,
        THA_NGAY_BAT,
        THA_AN_PHAT,
        THA_THOI_GIAN_TAM_GIAM,
        THA_THOI_GIAN_TAM_GIU,
        THA_THOI_GIAN_O_TRUOC,
        IS_DELETED
    FROM {{ source('qlpn_source', 'PN_THI_HANH_AN') }}
    WHERE NVL(IS_DELETED, 0) = 0
)

SELECT 
    THA_PNLAI_LICH_ID AS pham_nhan_id,
    CAST(THA_NGAY_BAT AS DATE) AS ngay_bat,
    TO_NUMBER(TO_CHAR(CAST(THA_NGAY_BAT AS DATE), 'YYYYMMDD')) AS ngay_bat_112,
    
    -- CHỌN THA_AN_PHAT (không phải THA_AN_PHAT_GOC)
    THA_AN_PHAT AS an_phat_text,
    
    -- Parse án phạt từ THA_AN_PHAT
    {{ fn_parse_thoi_gian_text('THA_AN_PHAT', 'nam') }} AS an_phat_nam,
    {{ fn_parse_thoi_gian_text('THA_AN_PHAT', 'thang') }} AS an_phat_thang,
    {{ fn_parse_thoi_gian_text('THA_AN_PHAT', 'ngay') }} AS an_phat_ngay,
    
    -- Check special sentence types
    CASE 
        WHEN LOWER(THA_AN_PHAT) LIKE '%tử hình%' THEN 1 
        ELSE 0 
    END AS is_tu_hinh,
    CASE 
        WHEN LOWER(THA_AN_PHAT) LIKE '%chung thân%' THEN 1 
        ELSE 0 
    END AS is_chung_than,
    
    -- Tạm giam
    CASE 
        WHEN THA_THOI_GIAN_TAM_GIAM IS NULL OR LOWER(THA_THOI_GIAN_TAM_GIAM) = 'không' THEN 0
        ELSE {{ fn_parse_thoi_gian_text('THA_THOI_GIAN_TAM_GIAM', 'nam') }}
    END AS tam_giam_nam,
    CASE 
        WHEN THA_THOI_GIAN_TAM_GIAM IS NULL OR LOWER(THA_THOI_GIAN_TAM_GIAM) = 'không' THEN 0
        ELSE {{ fn_parse_thoi_gian_text('THA_THOI_GIAN_TAM_GIAM', 'thang') }}
    END AS tam_giam_thang,
    CASE 
        WHEN THA_THOI_GIAN_TAM_GIAM IS NULL OR LOWER(THA_THOI_GIAN_TAM_GIAM) = 'không' THEN 0
        ELSE {{ fn_parse_thoi_gian_text('THA_THOI_GIAN_TAM_GIAM', 'ngay') }}
    END AS tam_giam_ngay,
    
    -- Tạm giữ
    CASE 
        WHEN THA_THOI_GIAN_TAM_GIU IS NULL OR LOWER(THA_THOI_GIAN_TAM_GIU) = 'không' THEN 0
        ELSE {{ fn_parse_thoi_gian_text('THA_THOI_GIAN_TAM_GIU', 'nam') }}
    END AS tam_giu_nam,
    CASE 
        WHEN THA_THOI_GIAN_TAM_GIU IS NULL OR LOWER(THA_THOI_GIAN_TAM_GIU) = 'không' THEN 0
        ELSE {{ fn_parse_thoi_gian_text('THA_THOI_GIAN_TAM_GIU', 'thang') }}
    END AS tam_giu_thang,
    CASE 
        WHEN THA_THOI_GIAN_TAM_GIU IS NULL OR LOWER(THA_THOI_GIAN_TAM_GIU) = 'không' THEN 0
        ELSE {{ fn_parse_thoi_gian_text('THA_THOI_GIAN_TAM_GIU', 'ngay') }}
    END AS tam_giu_ngay,
    
    -- Ở trước
    CASE 
        WHEN THA_THOI_GIAN_O_TRUOC IS NULL OR LOWER(THA_THOI_GIAN_O_TRUOC) = 'không' THEN 0
        ELSE {{ fn_parse_thoi_gian_text('THA_THOI_GIAN_O_TRUOC', 'nam') }}
    END AS o_truoc_nam,
    CASE 
        WHEN THA_THOI_GIAN_O_TRUOC IS NULL OR LOWER(THA_THOI_GIAN_O_TRUOC) = 'không' THEN 0
        ELSE {{ fn_parse_thoi_gian_text('THA_THOI_GIAN_O_TRUOC', 'thang') }}
    END AS o_truoc_thang,
    CASE 
        WHEN THA_THOI_GIAN_O_TRUOC IS NULL OR LOWER(THA_THOI_GIAN_O_TRUOC) = 'không' THEN 0
        ELSE {{ fn_parse_thoi_gian_text('THA_THOI_GIAN_O_TRUOC', 'ngay') }}
    END AS o_truoc_ngay,
    
    -- Original text
    THA_AN_PHAT,
    THA_THOI_GIAN_TAM_GIAM,
    THA_THOI_GIAN_TAM_GIU,
    THA_THOI_GIAN_O_TRUOC

FROM source_data
