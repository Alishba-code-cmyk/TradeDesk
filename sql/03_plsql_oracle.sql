-- TradeDesk PL/SQL (Oracle). Run after 01_ddl_dml.sql.  SET SERVEROUTPUT ON;
-- Transaction control demo
UPDATE users SET balance = balance - 5000 WHERE user_id = 1;
SAVEPOINT sp1;
UPDATE users SET balance = balance - 9000 WHERE user_id = 2;
ROLLBACK TO sp1;          -- undo only the second update
COMMIT;                   -- makes the first update permanent
CREATE SEQUENCE seq_order START WITH 100;
CREATE SEQUENCE seq_audit START WITH 1;

-- 1. FUNCTION
CREATE OR REPLACE FUNCTION get_portfolio_value(p_user NUMBER) RETURN NUMBER IS
  v_total NUMBER;
BEGIN
  SELECT NVL(SUM(h.qty * s.price),0) INTO v_total
  FROM holdings h JOIN stocks s ON s.stock_id = h.stock_id WHERE h.user_id = p_user;
  RETURN v_total;
END;
/
-- 2. STORED PROCEDURE (uses SAVEPOINT + exception handling)
CREATE OR REPLACE PROCEDURE place_order(p_user NUMBER, p_symbol VARCHAR2, p_side VARCHAR2, p_qty NUMBER) IS
  v_sid stocks.stock_id%TYPE; v_px stocks.price%TYPE; v_bal users.balance%TYPE;
BEGIN
  SAVEPOINT before_order;
  SELECT stock_id, price INTO v_sid, v_px FROM stocks WHERE symbol = p_symbol;
  SELECT balance INTO v_bal FROM users WHERE user_id = p_user;
  IF p_side = 'BUY' AND p_qty * v_px > v_bal THEN
    RAISE_APPLICATION_ERROR(-20001, 'Insufficient balance');
  END IF;
  INSERT INTO orders(order_id,user_id,stock_id,side,qty,price) VALUES (seq_order.NEXTVAL,p_user,v_sid,p_side,p_qty,v_px);
  IF p_side = 'BUY' THEN
    MERGE INTO holdings h USING dual ON (h.user_id = p_user AND h.stock_id = v_sid)
    WHEN MATCHED THEN UPDATE SET h.avg_price = ROUND((h.avg_price*h.qty + p_qty*v_px)/(h.qty+p_qty),2), h.qty = h.qty + p_qty
    WHEN NOT MATCHED THEN INSERT VALUES (p_user, v_sid, p_qty, v_px);
    UPDATE users SET balance = balance - p_qty*v_px WHERE user_id = p_user;
  ELSE
    UPDATE holdings SET qty = qty - p_qty WHERE user_id = p_user AND stock_id = v_sid;
    UPDATE users SET balance = balance + p_qty*v_px WHERE user_id = p_user;
  END IF;
  COMMIT;
EXCEPTION
  WHEN OTHERS THEN ROLLBACK TO before_order; DBMS_OUTPUT.PUT_LINE('Order failed: ' || SQLERRM);
END;
/
-- 3. CURSOR (explicit) - trade statement
CREATE OR REPLACE PROCEDURE print_statement(p_user NUMBER) IS
  CURSOR c_trades IS
    SELECT o.order_id, s.symbol, o.side, o.qty, o.price
    FROM orders o JOIN stocks s ON s.stock_id = o.stock_id WHERE o.user_id = p_user ORDER BY o.order_id;
  r c_trades%ROWTYPE;
BEGIN
  OPEN c_trades;
  LOOP
    FETCH c_trades INTO r; EXIT WHEN c_trades%NOTFOUND;
    DBMS_OUTPUT.PUT_LINE('#'||r.order_id||' '||r.side||' '||r.qty||' x '||r.symbol||' @ '||r.price);
  END LOOP;
  CLOSE c_trades;
END;
/
-- 4. TRIGGERS
CREATE OR REPLACE TRIGGER trg_price_audit AFTER UPDATE OF price ON stocks FOR EACH ROW
BEGIN
  INSERT INTO price_audit(log_id, stock_id, old_price, new_price) VALUES (seq_audit.NEXTVAL, :OLD.stock_id, :OLD.price, :NEW.price);
END;
/
CREATE OR REPLACE TRIGGER trg_no_oversell BEFORE INSERT ON orders FOR EACH ROW WHEN (NEW.side = 'SELL')
DECLARE v_held NUMBER;
BEGIN
  SELECT NVL(MAX(qty),0) INTO v_held FROM holdings WHERE user_id = :NEW.user_id AND stock_id = :NEW.stock_id;
  IF v_held < :NEW.qty THEN RAISE_APPLICATION_ERROR(-20002, 'Cannot sell more than you hold'); END IF;
END;
/
-- Test
EXEC place_order(5,'SUNPHARMA','BUY',10);
SELECT get_portfolio_value(5) FROM dual;
EXEC print_statement(1);
UPDATE stocks SET price = 3950 WHERE symbol = 'TCS';  -- fires trg_price_audit
