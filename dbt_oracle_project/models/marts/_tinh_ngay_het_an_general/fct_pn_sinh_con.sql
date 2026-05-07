{# ============================================================
   MODEL: fct_pn_sinh_con
   LAYER: marts
   CATEGORY: general
   TYPE: fact table
   
   Purpose: Final fact table for prisoner sentence calculations
   
   **Logic matches SP_TINH_NGAY_HET_AN_GENERAL:**
   
   ÁN_THỰC = ÁN_PHẠT - GIẢM_ÁN + TĂNG_ÁN
   
   GIẢM_ÁN = Tạm giam + Tạm giữ + Ở trước + Giảm án từ bảng
   TĂNG_ÁN = Trốn + TĐC + Hoãn
   
   DA = (SYSDATE - Các khoảng không tính từ SYSDATE) so với ngày bắt
   CON_LAI = ÁN_THỰC - DA
   
   **Dependencies:**
   - int_pn_sentence_adjustments
   
   **Upstream SP:** SP_TINH_NGAY_HET_AN_GENERAL
   ============================================================ #}

{{
    config(
        alias='FCT_PN_SINH_CON_DBT',
        materialized='view',
        tags=['marts', 'tinh_ngay_het_an_general', 'sentence', 'fact'],
        meta={
            'owner': 'Reporting Team',
            'category': 'tinh_ngay_het_an_general',
            'upstream_sp': 'SP_TINH_NGAY_HET_AN_GENERAL',
            'sensitivity': 'high'
        }
    )
}}

WITH base AS (
    SELECT
        s.pham_nhan_id,
        s.ngay_bat,
        s.an_phat_nam,
        s.an_phat_thang,
        s.an_phat_ngay,
        s.is_chung_than,
        s.is_tu_hinh,
        s.da_ra_trai,
        s.ngay_ra_trai,
        s.nam_tam_giam,
        s.thang_tam_giam,
        s.ngay_tam_giam,
        s.nam_tam_giu,
        s.thang_tam_giu,
        s.ngay_tam_giu,
        s.nam_o_truoc,
        s.thang_o_truoc,
        s.ngay_o_truoc,
        s.tong_giam_nam,
        s.tong_giam_thang,
        s.tong_giam_ngay,
        s.tong_ngay_tron,
        s.tong_ngay_tdc,
        s.tong_ngay_hoan
    FROM {{ ref('int_pn_sentence_adjustments') }} s
),

calc AS (
    SELECT
        b.pham_nhan_id,
        b.ngay_bat,
        
        -- Án phạt gốc
        NVL(b.an_phat_nam, 0) AS an_phat_nam,
        NVL(b.an_phat_thang, 0) AS an_phat_thang,
        NVL(b.an_phat_ngay, 0) AS an_phat_ngay,
        
        -- GIẢM án: Tạm giam + Tạm giữ + Ở trước
        NVL(b.nam_tam_giam, 0) AS nam_tam_giam,
        NVL(b.thang_tam_giam, 0) AS thang_tam_giam,
        NVL(b.ngay_tam_giam, 0) AS ngay_tam_giam,
        NVL(b.nam_tam_giu, 0) AS nam_tam_giu,
        NVL(b.thang_tam_giu, 0) AS thang_tam_giu,
        NVL(b.ngay_tam_giu, 0) AS ngay_tam_giu,
        NVL(b.nam_o_truoc, 0) AS nam_o_truoc,
        NVL(b.thang_o_truoc, 0) AS thang_o_truoc,
        NVL(b.ngay_o_truoc, 0) AS ngay_o_truoc,
        
        -- GIẢM án: từ bảng GIAM_THOI_HANS
        NVL(b.tong_giam_nam, 0) AS tong_giam_nam,
        NVL(b.tong_giam_thang, 0) AS tong_giam_thang,
        NVL(b.tong_giam_ngay, 0) AS tong_giam_ngay,
        
        -- TĂNG án
        NVL(b.tong_ngay_tron, 0) AS tong_ngay_tron,
        NVL(b.tong_ngay_tdc, 0) AS tong_ngay_tdc,
        NVL(b.tong_ngay_hoan, 0) AS tong_ngay_hoan,
        
        -- Special flags
        b.is_chung_than,
        b.is_tu_hinh,
        b.da_ra_trai,
        b.ngay_ra_trai,
        
        -- Tổng GIẢM án
        NVL(b.nam_tam_giam, 0) + NVL(b.nam_tam_giu, 0) + NVL(b.nam_o_truoc, 0) + NVL(b.tong_giam_nam, 0) AS tong_giam_nam_all,
        NVL(b.thang_tam_giam, 0) + NVL(b.thang_tam_giu, 0) + NVL(b.thang_o_truoc, 0) + NVL(b.tong_giam_thang, 0) AS tong_giam_thang_all,
        NVL(b.ngay_tam_giam, 0) + NVL(b.ngay_tam_giu, 0) + NVL(b.ngay_o_truoc, 0) + NVL(b.tong_giam_ngay, 0) AS tong_giam_ngay_all,
        
        -- Tổng TĂNG án
        NVL(b.tong_ngay_tron, 0) + NVL(b.tong_ngay_tdc, 0) + NVL(b.tong_ngay_hoan, 0) AS tong_tang_ngay_all
        
    FROM base b
)

SELECT
    pham_nhan_id,
    ngay_bat,
    
    -- ÁN PHẠT GỐC
    an_phat_nam,
    an_phat_thang,
    an_phat_ngay,
    
    -- ÁN THỰC
    CASE WHEN is_tu_hinh = 1 OR is_chung_than = 1 THEN NULL
    ELSE GREATEST(
        an_phat_nam - tong_giam_nam_all,
        0
    )
    END AS an_thuc_nam,
    
    CASE WHEN is_tu_hinh = 1 OR is_chung_than = 1 THEN NULL
    ELSE GREATEST(
        an_phat_thang - tong_giam_thang_all,
        0
    )
    END AS an_thuc_thang,
    
    CASE WHEN is_tu_hinh = 1 OR is_chung_than = 1 THEN NULL
    ELSE GREATEST(
        an_phat_ngay - tong_giam_ngay_all + tong_tang_ngay_all,
        0
    )
    END AS an_thuc_ngay,
    
    -- ĐÃ CHẤP HÀNH (days từ ngày bắt đến hôm nay hoặc ngày ra trại)
    CASE 
        WHEN da_ra_trai = 1 THEN TRUNC(CAST(ngay_ra_trai AS DATE)) - TRUNC(ngay_bat)
        ELSE TRUNC(CURRENT_DATE) - TRUNC(ngay_bat)
    END AS tong_ngay_da_chap_hanh,
    
    -- NGÀY HẾT HẠN
    CASE 
        WHEN is_tu_hinh = 1 OR is_chung_than = 1 THEN NULL
        WHEN an_phat_nam = 0 AND an_phat_thang = 0 AND an_phat_ngay = 0 THEN ngay_bat
        ELSE ngay_bat + (an_phat_nam - tong_giam_nam_all) * 365 + (an_phat_thang - tong_giam_thang_all) * 30 + (an_phat_ngay - tong_giam_ngay_all + tong_tang_ngay_all)
    END AS ngay_het_han,
    
    -- TRẠNG THÁI
    CASE 
        WHEN da_ra_trai = 1 THEN 'DA_RA_TRAI'
        WHEN is_tu_hinh = 1 THEN 'TU_HINH'
        WHEN is_chung_than = 1 THEN 'CHUNG_THAN'
        WHEN an_phat_nam = 0 AND an_phat_thang = 0 AND an_phat_ngay = 0 THEN 'HET_AN'
        ELSE 'DANG_CHAP_HANH'
    END AS trang_thai,
    
    -- Flags
    is_chung_than,
    is_tu_hinh,
    da_ra_trai,
    ngay_ra_trai,
    
    -- Chi tiết GIẢM án
    nam_tam_giam,
    thang_tam_giam,
    ngay_tam_giam,
    nam_tam_giu,
    thang_tam_giu,
    ngay_tam_giu,
    nam_o_truoc,
    thang_o_truoc,
    ngay_o_truoc,
    tong_giam_nam,
    tong_giam_thang,
    tong_giam_ngay,
    
    -- Chi tiết TĂNG án
    tong_ngay_tron,
    tong_ngay_tdc,
    tong_ngay_hoan,
    
    -- Tính toán
    CURRENT_DATE AS ngay_tinh_toan
    
FROM calc
