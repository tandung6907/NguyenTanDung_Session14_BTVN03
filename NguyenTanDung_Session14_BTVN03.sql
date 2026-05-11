use homework_ss14;

-- PHÂN TÍCH I/O & GIẢI PHÁP
-- 1. xác định tham số đầu vào và đầu ra:
--    đầu vào (in):
--      p_patient_id   int  : mã bệnh nhân
--      p_medicine_id  int  : mã thuốc
--      p_quantity     int  : số lượng cấp phát
--    đầu ra (out):
--      p_message  varchar(255) : thông báo trạng thái trả về màn hình
--
--    lý do chọn OUT:
--      thủ tục chỉ cần GHI thông báo ra ngoài cho caller đọc, không cần
--      đọc lại giá trị cũ của p_message -> dùng OUT là phù hợp nhất.
--      (inout dùng khi cần vừa đọc vừa ghi cùng một tham số)

-- 2. giải pháp & các bước thực hiện:
--    bước 1 : start transaction
--    bước 2 : select stock, price from medicines for update  (khóa dòng)
--    bước 3 : nếu p_quantity > stock -> rollback + set p_message lỗi + thoát
--    bước 4 : update medicines set stock = stock - p_quantity
--    bước 5 : tính v_cost = p_quantity * v_price
--             update patient_invoices set total_due = total_due + v_cost
--    bước 6 : commit + set p_message thành công

-- TRIỂN KHAI MÃ NGUỒN
drop procedure if exists dispensemedicine;

delimiter //

create procedure dispensemedicine(
    in  p_patient_id   int,
    in  p_medicine_id  int,
    in  p_quantity     int,
    out p_message      varchar(255)
)
begin
    -- khai báo biến cục bộ
    declare v_stock   int            default 0;
    declare v_price   decimal(18,2)  default 0;
    declare v_cost    decimal(18,2)  default 0;

    -- handler tự động rollback khi gặp bất kỳ lỗi sql nào
    declare exit handler for sqlexception
    begin
        rollback;
        set p_message = 'lỗi hệ thống: giao dịch cấp phát thuốc đã bị hủy!';
    end;

    -- bắt đầu giao dịch
    start transaction;

    -- bước 2: lấy thông tin thuốc và khóa dòng để tránh race condition
    select stock, price
    into   v_stock, v_price
    from   medicines
    where  medicine_id = p_medicine_id
    for update;

    -- bước 3: kiểm tra tồn kho có đủ không
    if p_quantity > v_stock then
        rollback;
        set p_message = 'lỗi: số lượng tồn kho không đủ';
        leave dispensemedicine;
    end if;

    -- bước 4: trừ số lượng trong kho thuốc
    update medicines
    set    stock = stock - p_quantity
    where  medicine_id = p_medicine_id;

    -- bước 5: tính chi phí và cộng dồn vào công nợ bệnh nhân
    set v_cost = p_quantity * v_price;

    update patient_invoices
    set    total_due    = total_due + v_cost,
           last_updated = current_timestamp
    where  patient_id = p_patient_id;

    -- bước 6: commit và thông báo thành công
    commit;
    set p_message = 'đã cấp phát thành công';

end //

delimiter ;


-- KIỂM THỬ 2 KỊCH BẢN
-- xem trạng thái dữ liệu trước khi test
select 'du lieu truoc khi test' as ghi_chu;
select medicine_id, name, price, stock from medicines;
select patient_id, total_due from patient_invoices;

-- test 1: cấp phát hợp lệ
-- cấp 3 viên amoxicillin 500mg (medicine_id=1, giá=15,000, stock=100)
-- cho bệnh nhân 1 (patient_invoices.total_due hiện = 1,300,000 sau bài trước)
-- kết quả mong đợi:
--   p_message = 'đã cấp phát thành công'
--   medicines stock: 100 - 3 = 97
--   patient_invoices total_due: + (3 * 15,000) = + 45,000
set @msg1 = '';
call dispensemedicine(1, 1, 3, @msg1);
select 'test case 1 - cap phat hop le' as ten_test, @msg1 as thong_bao;
select medicine_id, name, stock as ton_kho_sau from medicines where medicine_id = 1;
select patient_id, total_due as cong_no_sau from patient_invoices where patient_id = 1;

-- test 2: số lượng vượt quá tồn kho
-- cấp 10 viên panadol extra (medicine_id=2, stock=5) -> 10 > 5
-- kết quả mong đợi:
--   p_message = 'lỗi: số lượng tồn kho không đủ'
--   stock và công nợ không thay đổi (rollback)
set @msg2 = '';
call dispensemedicine(2, 2, 10, @msg2);
select 'test case 2 - vuot qua ton kho' as ten_test, @msg2 as thong_bao;
select medicine_id, name, stock as ton_kho_khong_doi from medicines where medicine_id = 2;
select patient_id, total_due as cong_no_khong_doi from patient_invoices where patient_id = 2;


-- xem trạng thái dữ liệu sau khi test
select 'du lieu sau khi test' as ghi_chu;
select medicine_id, name, price, stock from medicines;
select patient_id, total_due from patient_invoices;