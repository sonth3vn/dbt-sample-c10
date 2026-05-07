{# ============================================================
   MODEL: int_pn_sentence_base
   LAYER: intermediate
   CATEGORY: general
   
   Purpose: Intermediate model combining base sentence data
   
   **Chức năng:**
   - Join dữ liệu từ stg_pn_thi_hanh_an
   - Join với stg_pn_ket_thuc_ra_train (release info)
   - Kiểm tra đã ra trại hay chưa
   
   **Dependencies:**
   - stg_pn_thi_hanh_an
   - stg_pn_ket_thuc_ra_train
   
   **Upstream SP:** SP_TINH_NGAY_HET_AN_GENERAL
   ============================================================ #}

{{
    config(
        alias='INT_PN_SENTENCE_BASE_DBT',
        materialized='view',
        tags=['intermediate', 'tinh_ngay_het_an_general', 'sentence'],
        meta={
            'owner': 'Reporting Team',
            'category': 'tinh_ngay_het_an_general',
            'upstream_sp': 'SP_TINH_NGAY_HET_AN_GENERAL'
        }
    )
}}

SELECT
    tha.pham_nhan_id,
    tha.ngay_bat_112,
    tha.ngay_bat,
    
    -- Án phạt gốc
    tha.an_phat_nam,
    tha.an_phat_thang,
    tha.an_phat_ngay,
    
    -- Special sentence types
    tha.is_chung_than,
    tha.is_chung_than_30,
    tha.is_chung_than_20,
    tha.is_tu_hinh,
    
    -- Tạm giam
    tha.tam_giam_nam,
    tha.tam_giam_thang,
    tha.tam_giam_ngay,
    
    -- Tạm giữ
    tha.tam_giu_nam,
    tha.tam_giu_thang,
    tha.tam_giu_ngay,
    
    -- Ở trước
    tha.o_truoc_nam,
    tha.o_truoc_thang,
    tha.o_truoc_ngay,
    
    -- Original text fields for reference
    tha.tha_an_phat_goc,
    tha.tha_thoi_gian_tam_giam,
    tha.tha_thoi_gian_tam_giu,
    tha.tha_thoi_gian_o_truoc,
    
    -- Check if released
    CASE WHEN ktrt.ngay_ra_trai IS NOT NULL THEN 1 ELSE 0 END AS da_ra_trai,
    ktrt.ngay_ra_trai
    
FROM {{ ref('stg_pn_thi_hanh_an') }} tha
LEFT JOIN {{ ref('stg_pn_ket_thuc_ra_train') }} ktrt
    ON tha.pham_nhan_id = ktrt.pham_nhan_id
