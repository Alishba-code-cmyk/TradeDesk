import sqlite3, os
HERE = os.path.dirname(os.path.abspath(__file__))
TRIGGERS = """
CREATE TRIGGER trg_price_audit AFTER UPDATE OF price ON stocks
BEGIN
  INSERT INTO price_audit(log_id, stock_id, old_price, new_price)
  VALUES ((SELECT IFNULL(MAX(log_id),0)+1 FROM price_audit), OLD.stock_id, OLD.price, NEW.price);
END;
CREATE TRIGGER trg_no_oversell BEFORE INSERT ON orders WHEN NEW.side='SELL'
BEGIN
  SELECT RAISE(ABORT,'Cannot sell more than you hold')
  WHERE IFNULL((SELECT qty FROM holdings WHERE user_id=NEW.user_id AND stock_id=NEW.stock_id),0) < NEW.qty;
END;
"""
def connect(path=":memory:"):
    new = path == ":memory:" or not os.path.exists(path)
    c = sqlite3.connect(path); c.isolation_level = None  # manual COMMIT/ROLLBACK
    c.execute("PRAGMA foreign_keys=ON")
    if new:
        c.executescript(open(os.path.join(HERE,"sql","01_ddl_dml.sql")).read()); c.executescript(TRIGGERS)
    return c

def portfolio_value(c, uid):            # = PL/SQL FUNCTION get_portfolio_value
    return c.execute("SELECT IFNULL(SUM(current_value),0) FROM v_portfolio WHERE user_id=?", (uid,)).fetchone()[0]

def place_order(c, uid, symbol, side, qty):   # = PL/SQL PROCEDURE place_order
    st = c.execute("SELECT stock_id, price FROM stocks WHERE symbol=?", (symbol,)).fetchone()
    if not st: raise ValueError("Unknown symbol")
    sid, px = st; cost = qty*px
    c.execute("BEGIN"); c.execute("SAVEPOINT before_order")
    try:
        bal = c.execute("SELECT balance FROM users WHERE user_id=?", (uid,)).fetchone()[0]
        if side == "BUY" and cost > bal: raise ValueError("Insufficient balance")
        oid = c.execute("SELECT IFNULL(MAX(order_id),0)+1 FROM orders").fetchone()[0]
        c.execute("INSERT INTO orders(order_id,user_id,stock_id,side,qty,price) VALUES(?,?,?,?,?,?)", (oid,uid,sid,side,qty,px))
        if side == "BUY":
            c.execute("""INSERT INTO holdings VALUES(?,?,?,?) ON CONFLICT(user_id,stock_id) DO UPDATE SET
              avg_price=ROUND((avg_price*qty+excluded.qty*excluded.avg_price)/(qty+excluded.qty),2), qty=qty+excluded.qty""",(uid,sid,qty,px))
            c.execute("UPDATE users SET balance=balance-? WHERE user_id=?", (cost,uid))
        else:
            c.execute("UPDATE holdings SET qty=qty-? WHERE user_id=? AND stock_id=?", (qty,uid,sid))
            c.execute("UPDATE users SET balance=balance+? WHERE user_id=?", (cost,uid))
        c.execute("COMMIT"); return oid
    except Exception:
        c.execute("ROLLBACK TO before_order"); c.execute("ROLLBACK"); raise

def statement(c, uid):                  # = PL/SQL CURSOR loop
    cur = c.execute("SELECT o.order_id,s.symbol,o.side,o.qty,o.price FROM orders o JOIN stocks s ON s.stock_id=o.stock_id WHERE o.user_id=? ORDER BY o.order_id",(uid,))
    lines = []
    while (r := cur.fetchone()): lines.append(f"#{r[0]:<3}{r[2]:<5}{r[3]:>4} x {r[1]:<9}@ {r[4]:>9.2f}  = {r[3]*r[4]:>11.2f}")
    return lines

def update_price(c, symbol, new): c.execute("UPDATE stocks SET price=? WHERE symbol=?", (new,symbol))
