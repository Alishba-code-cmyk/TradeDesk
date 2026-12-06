-- TradeDesk: DDL, keys/constraints, normalisation, DML, views (portable Oracle/SQLite)
-- STEP 1: UNNORMALISED (UNF) flat table - everything repeated in every row
CREATE TABLE raw_trade_data (
  user_name VARCHAR2(50), email VARCHAR2(80), city VARCHAR2(40),
  symbol VARCHAR2(15), company VARCHAR2(60), sector VARCHAR2(30),
  side VARCHAR2(4), qty NUMBER(8), trade_price NUMBER(10,2));
INSERT INTO raw_trade_data VALUES ('Aarav Sharma','aarav@mail.com','Jalandhar','RELIANCE','Reliance Industries','Energy','BUY',10,2450.50);
INSERT INTO raw_trade_data VALUES ('Aarav Sharma','aarav@mail.com','Jalandhar','TCS','Tata Consultancy','IT','BUY',5,3890.00);
INSERT INTO raw_trade_data VALUES ('Aarav Sharma','aarav@mail.com','Jalandhar','RELIANCE','Reliance Industries','Energy','SELL',4,2500.00);
INSERT INTO raw_trade_data VALUES ('Simran Kaur','simran@mail.com','Ludhiana','HDFCBANK','HDFC Bank','Banking','BUY',20,1650.00);
INSERT INTO raw_trade_data VALUES ('Simran Kaur','simran@mail.com','Ludhiana','INFY','Infosys','IT','BUY',15,1500.00);
INSERT INTO raw_trade_data VALUES ('Rohan Mehta','rohan@mail.com','Delhi','RELIANCE','Reliance Industries','Energy','BUY',8,2450.50);
INSERT INTO raw_trade_data VALUES ('Rohan Mehta','rohan@mail.com','Delhi','TCS','Tata Consultancy','IT','BUY',4,3890.00);
INSERT INTO raw_trade_data VALUES ('Neha Verma','neha@mail.com','Chandigarh','HDFCBANK','HDFC Bank','Banking','BUY',30,1650.00);

-- STEP 2: 3NF tables (DDL + PRIMARY/FOREIGN/UNIQUE/CHECK/NOT NULL/DEFAULT)
CREATE TABLE sectors (
  sector_id NUMBER PRIMARY KEY,
  sector_name VARCHAR2(30) NOT NULL UNIQUE);
CREATE TABLE stocks (
  stock_id NUMBER PRIMARY KEY,
  symbol VARCHAR2(15) NOT NULL UNIQUE,
  company VARCHAR2(60) NOT NULL,
  sector_id NUMBER NOT NULL REFERENCES sectors(sector_id),
  price NUMBER(10,2) NOT NULL CHECK (price > 0));
CREATE TABLE users (
  user_id NUMBER PRIMARY KEY,
  name VARCHAR2(50) NOT NULL,
  email VARCHAR2(80) NOT NULL UNIQUE,
  city VARCHAR2(40),
  referred_by NUMBER REFERENCES users(user_id),
  balance NUMBER(12,2) DEFAULT 100000 CHECK (balance >= 0));
CREATE TABLE orders (
  order_id NUMBER PRIMARY KEY,
  user_id NUMBER NOT NULL REFERENCES users(user_id),
  stock_id NUMBER NOT NULL REFERENCES stocks(stock_id),
  side VARCHAR2(4) NOT NULL CHECK (side IN ('BUY','SELL')),
  qty NUMBER(8) NOT NULL CHECK (qty > 0),
  price NUMBER(10,2) NOT NULL,
  order_time TIMESTAMP DEFAULT CURRENT_TIMESTAMP);
CREATE TABLE holdings (
  user_id NUMBER REFERENCES users(user_id),
  stock_id NUMBER REFERENCES stocks(stock_id),
  qty NUMBER(8) NOT NULL CHECK (qty >= 0),
  avg_price NUMBER(10,2) NOT NULL,
  PRIMARY KEY (user_id, stock_id));          -- composite key
CREATE TABLE price_audit (
  log_id NUMBER PRIMARY KEY,
  stock_id NUMBER, old_price NUMBER(10,2), new_price NUMBER(10,2),
  changed_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP);

-- STEP 3: UNF -> 1NF/2NF/3NF migration using INSERT ... SELECT
INSERT INTO sectors SELECT ROW_NUMBER() OVER (ORDER BY sector), sector
  FROM (SELECT DISTINCT sector FROM raw_trade_data);
INSERT INTO stocks SELECT ROW_NUMBER() OVER (ORDER BY r.symbol), r.symbol, r.company, s.sector_id, r.p
  FROM (SELECT symbol, company, sector, MAX(trade_price) p FROM raw_trade_data GROUP BY symbol, company, sector) r
  JOIN sectors s ON s.sector_name = r.sector;
INSERT INTO users (user_id, name, email, city)
  SELECT ROW_NUMBER() OVER (ORDER BY email), name, email, city
  FROM (SELECT DISTINCT user_name name, email, city FROM raw_trade_data);
INSERT INTO orders (order_id, user_id, stock_id, side, qty, price)
  SELECT ROW_NUMBER() OVER (ORDER BY r.email, r.symbol, r.side), u.user_id, s.stock_id, r.side, r.qty, r.trade_price
  FROM raw_trade_data r JOIN users u ON u.email = r.email JOIN stocks s ON s.symbol = r.symbol;
INSERT INTO holdings
  SELECT user_id, stock_id,
         SUM(CASE WHEN side='BUY' THEN qty ELSE -qty END),
         ROUND(SUM(CASE WHEN side='BUY' THEN qty*price ELSE 0 END)/SUM(CASE WHEN side='BUY' THEN qty ELSE 0 END),2)
  FROM orders GROUP BY user_id, stock_id;

-- STEP 4: DML - INSERT / UPDATE / DELETE
INSERT INTO sectors VALUES (4, 'Pharma');
INSERT INTO stocks VALUES (5, 'SUNPHARMA', 'Sun Pharma', 4, 1100.00);
INSERT INTO stocks VALUES (6, 'WIPRO', 'Wipro Ltd', 2, 480.00);
INSERT INTO users VALUES (5, 'Karan Singh', 'karan@mail.com', 'Amritsar', NULL, 50000);
INSERT INTO users VALUES (6, 'Meera Joshi', 'meera@mail.com', 'Delhi', NULL, 75000);
UPDATE users SET referred_by = (SELECT user_id FROM users WHERE email='aarav@mail.com') WHERE email IN ('simran@mail.com','rohan@mail.com','karan@mail.com');
UPDATE users SET referred_by = (SELECT user_id FROM users WHERE email='simran@mail.com') WHERE email = 'neha@mail.com';
UPDATE stocks SET price = 1120.00 WHERE symbol = 'SUNPHARMA';
DELETE FROM stocks WHERE symbol = 'WIPRO';

-- STEP 5: VIEWS
CREATE VIEW v_portfolio AS
  SELECT u.user_id, u.name, s.symbol, h.qty, h.avg_price, s.price AS ltp,
         ROUND(h.qty*s.price,2) AS current_value,
         ROUND(h.qty*(s.price-h.avg_price),2) AS pnl
  FROM holdings h JOIN users u ON u.user_id=h.user_id JOIN stocks s ON s.stock_id=h.stock_id;
CREATE VIEW v_sector_turnover AS
  SELECT sc.sector_name, SUM(o.qty*o.price) AS turnover
  FROM orders o JOIN stocks s ON s.stock_id=o.stock_id JOIN sectors sc ON sc.sector_id=s.sector_id
  GROUP BY sc.sector_name;
