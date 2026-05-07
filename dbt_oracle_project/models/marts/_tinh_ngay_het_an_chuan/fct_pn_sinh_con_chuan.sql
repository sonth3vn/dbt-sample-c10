{# ============================================================
   MODEL: fct_pn_sinh_con_chuan
   LAYER: marts
   CATEGORY: chuan
   TYPE: fact table
   
   Purpose: Final fact table for CHUAN - matches SP_TINH_NGAY_HET_AN_CHUAN
   
   **Logic summary:**
   1. If released → DA = full sentence, NGAY_HET_HAN = NGAY_THA
   2. If tử hình/chung thân → NGAY_HET_HAN = NULL
   3. ÁN_THỰC = ÁN_PHẠT - GIẢM - TẠM_GIAM - TẠM_GIỮ - Ở_TRƯỚC
      (Convert months to years as needed)
   4. NGAY_HET_HAN = ngày_bắt + ÁN_THỰC
   5. DA = min(current_date, NGAY_HET_HAN) - ngày_bắt
   
   **Key differences from GENERAL:**
   - No Trốn/TĐC/Hoãn adjustments
   - Uses ADD_MONTHS for month/year conversion
   - Output includes thong_bao (message)
   
   **Dependencies:**
   - int_pn_sentence_base_chuan
   
   **Upstream SP:** SP_TINH_NGAY_HET_AN_CHUAN
   ============================================================ #}

{{
    config(
        alias='FCT_PN_SINH_CON_CHUAN_DBT',
        materialized='view',
        tags=['marts', 'tinh_ngay_het_an_chuan', 'sentence', 'fact'],
        meta={
            'owner': 'Reporting Team',
            'category': 'tinh_ngay_het_an_chuan',
            'upstream_sp': 'SP_TINH_NGAY_HET_AN_CHUAN',
            'sensitivity': 'high',
            'variant': 'chuan'
        }
    )
}}

WITH base_calc AS (
    SELECT
        s.pham_nhan_id,
        s.ngay_bat,
        s.an_phat_text,
        s.an_phat_nam,
        s.an_phat_thang,
        s.an_phat_ngay,
        s.is_tu_hinh,
        s.is_chung_than,
        s.da_ra_trai,
        s.ngay_tha,
        s.ngay_tha_112,
        
        -- Tổng giảm từ tất cả các nguồn
        s.tong_giam_all_nam,
        s.tong_giam_all_thang,
        s.tong_giam_all_ngay,
        
        -- Tổng tạm giam
        s.tong_tam_giam_nam,
        s.tong_tam_giam_thang,
        s.tong_tam_giam_ngay,
        
        -- Chi tiết giảm
        s.tam_giam_nam, s.tam_giam_thang, s.tam_giam_ngay,
        s.tam_giu_nam, s.tam_giu_thang, s.tam_giu_ngay,
        s.o_truoc_nam, s.o_truoc_thang, s.o_truoc_ngay,
        s.giam_tu_bang_nam, s.giam_tu_bang_thang, s.giam_tu_bang_ngay,
        s.so_lan_giam
        
    FROM {{ ref('int_pn_sentence_base_chuan') }} s
),

-- Tính ÁN THỰC (sau khi trừ giảm án)
an_thuc_calc AS (
    SELECT
        b.*,
        
        -- ÁN_PHẠT sau khi trừ giảm từ bảng GIAM_THOI_HANS
        (b.an_phat_nam - b.giam_tu_bang_nam) AS an_sau_giam_bang_nam,
        (b.an_phat_thang - b.giam_tu_bang_thang) AS an_sau_giam_bang_thang,
        (b.an_phat_ngay - b.giam_tu_bang_ngay) AS an_sau_giam_bang_ngay,
        
        -- ÁN_PHẠT sau khi trừ TẠM GIAM + TẠM GIỮ + Ở TRƯỚC
        GREATEST((b.an_phat_nam - b.giam_tu_bang_nam) - b.tong_tam_giam_nam, 0) AS an_sau_tam_giam_nam,
        GREATEST((b.an_phat_thang - b.giam_tu_bang_thang) - b.tong_tam_giam_thang, 0) AS an_sau_tam_giam_thang,
        GREATEST((b.an_phat_ngay - b.giam_tu_bang_ngay) - b.tong_tam_giam_ngay, 0) AS an_sau_tam_giam_ngay
        
    FROM base_calc b
),

-- Chuyển đổi tháng sang năm (30 ngày = 1 tháng, 12 tháng = 1 năm)
an_normalized AS (
    SELECT
        a.*,
        
        -- Tổng số ngày sau khi giảm
        (a.an_sau_tam_giam_nam * 365) + (a.an_sau_tam_giam_thang * 30) + a.an_sau_tam_giam_ngay AS tong_ngay_sau_giam,
        
        -- Chuyển đổi: 365 ngày = 1 năm, 30 ngày = 1 tháng
        TRUNC((a.an_sau_tam_giam_nam * 365 + a.an_sau_tam_giam_thang * 30 + a.an_sau_tam_giam_ngay) / 365) AS an_thuc_nam,
        TRUNC(MOD((a.an_sau_tam_giam_nam * 365 + a.an_sau_tam_giam_thang * 30 + a.an_sau_tam_giam_ngay), 365) / 30) AS an_thuc_thang,
        MOD((a.an_sau_tam_giam_nam * 365 + a.an_sau_tam_giam_thang * 30 + a.an_sau_tam_giam_ngay), 30) AS an_thuc_ngay
        
    FROM an_thuc_calc a
),

-- Tính ngày hết hạn
final_calc AS (
    SELECT
        n.*,
        
        -- Check special cases
        CASE 
            WHEN n.da_ra_trai = 1 THEN 1  -- Đã ra trại
            WHEN n.is_tu_hinh = 1 OR n.is_chung_than = 1 THEN 2  -- Tử hình/Chung thân
            WHEN n.tong_ngay_sau_giam <= 0 THEN 3  -- Đã hết án
            ELSE 4  -- Bình thường
        END AS case_type,
        
        -- NGÀY HẾT HẠN
        CASE
            WHEN n.da_ra_trai = 1 THEN n.ngay_tha
            WHEN n.is_tu_hinh = 1 OR n.is_chung_than = 1 THEN NULL
            WHEN n.tong_ngay_sau_giam <= 0 THEN n.ngay_bat
            ELSE ADD_MONTHS(n.ngay_bat, n.an_thuc_nam * 12 + n.an_thuc_thang) + n.an_thuc_ngay
        END AS ngay_het_han_calc,
        
        -- Tính DA khi đã ra trại (tổng số ngày)
        CASE WHEN n.da_ra_trai = 1 
            THEN TRUNC(n.ngay_tha) - TRUNC(n.ngay_bat)
            ELSE NULL 
        END AS da_sau_ra_trai_ngay
        
    FROM an_normalized n
)

SELECT
    f.pham_nhan_id,
    f.ngay_bat,
    
    -- ÁN PHẠT GỐC
    f.an_phat_nam,
    f.an_phat_thang,
    f.an_phat_ngay,
    f.an_phat_text,
    
    -- TRẠNG THÁI
    CASE f.case_type
        WHEN 1 THEN 'DA_RA_TRAI'
        WHEN 2 THEN CASE WHEN f.is_tu_hinh = 1 THEN 'TU_HINH' ELSE 'CHUNG_THAN' END
        WHEN 3 THEN 'HET_AN'
        ELSE 'DANG_CHAP_HANH'
    END AS trang_thai,
    
    -- ÁN THỰC
    -- Khi đã ra trại: ÁN_THỰC = thời gian đã chấp hành thực tế
    -- Tử hình/Chung thân: NULL
    CASE WHEN f.case_type = 2 THEN NULL
         WHEN f.case_type = 1 THEN 
            TRUNC(f.da_sau_ra_trai_ngay / 365)
    ELSE f.an_thuc_nam END AS an_thuc_nam,
    
    CASE WHEN f.case_type = 2 THEN NULL
         WHEN f.case_type = 1 THEN 
            TRUNC(MOD(f.da_sau_ra_trai_ngay, 365) / 30)
    ELSE f.an_thuc_thang END AS an_thuc_thang,
    
    CASE WHEN f.case_type = 2 THEN NULL
         WHEN f.case_type = 1 THEN 
            MOD(f.da_sau_ra_trai_ngay, 30)
    ELSE f.an_thuc_ngay END AS an_thuc_ngay,
    
    -- NGÀY HẾT HẠN
    f.ngay_het_han_calc AS ngay_het_han,
    
    -- ĐÃ CHẤP HÀNH (days)
    CASE
        WHEN f.da_ra_trai = 1 THEN TRUNC(f.ngay_tha) - TRUNC(f.ngay_bat)
        WHEN f.case_type = 2 THEN NULL
        WHEN TRUNC(SYSDATE) >= TRUNC(f.ngay_het_han_calc) THEN f.tong_ngay_sau_giam
        ELSE TRUNC(SYSDATE) - TRUNC(f.ngay_bat)
    END AS tong_ngay_da_chap_hanh,
    
    -- ĐÃ CHẤP HÀNH (năm/tháng/ngày)
    CASE WHEN f.case_type = 2 THEN NULL
        WHEN f.da_ra_trai = 1 THEN f.an_thuc_nam
        WHEN TRUNC(SYSDATE) >= TRUNC(f.ngay_het_han_calc) THEN f.an_thuc_nam
        ELSE TRUNC((TRUNC(SYSDATE) - TRUNC(f.ngay_bat)) / 365)
    END AS da_chap_hanh_nam,
    
    CASE WHEN f.case_type = 2 THEN NULL
        WHEN f.da_ra_trai = 1 THEN f.an_thuc_thang
        WHEN TRUNC(SYSDATE) >= TRUNC(f.ngay_het_han_calc) THEN f.an_thuc_thang
        ELSE TRUNC(MOD((TRUNC(SYSDATE) - TRUNC(f.ngay_bat)), 365) / 30)
    END AS da_chap_hanh_thang,
    
    CASE WHEN f.case_type = 2 THEN NULL
        WHEN f.da_ra_trai = 1 THEN f.an_thuc_ngay
        WHEN TRUNC(SYSDATE) >= TRUNC(f.ngay_het_han_calc) THEN f.an_thuc_ngay
        ELSE MOD((TRUNC(SYSDATE) - TRUNC(f.ngay_bat)), 30)
    END AS da_chap_hanh_ngay,
    
    -- Flags
    f.da_ra_trai,
    f.ngay_tha,
    f.is_tu_hinh,
    f.is_chung_than,
    
    -- Chi tiết giảm
    f.tam_giam_nam, f.tam_giam_thang, f.tam_giam_ngay,
    f.tam_giu_nam, f.tam_giu_thang, f.tam_giu_ngay,
    f.o_truoc_nam, f.o_truoc_thang, f.o_truoc_ngay,
    f.giam_tu_bang_nam, f.giam_tu_bang_thang, f.giam_tu_bang_ngay,
    f.tong_tam_giam_nam, f.tong_tam_giam_thang, f.tong_tam_giam_ngay,
    f.tong_giam_all_nam, f.tong_giam_all_thang, f.tong_giam_all_ngay,
    f.so_lan_giam,
    
    -- Ngày tính toán
    SYSDATE AS ngay_tinh_toan
    
FROM final_calc f
