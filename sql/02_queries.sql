-- TradeDesk: advanced queries and joins (generated from queries.py)

-- Inbuilt (Numeric): Numeric functions
SELECT symbol, price, ROUND(price*1.18,1) AS price_with_gst, ABS(price-2000) AS gap_from_2000 FROM stocks ORDER BY price DESC;

-- Inbuilt (Character): Character functions
SELECT UPPER(name) AS name_caps, LENGTH(email) AS email_len, SUBSTR(email,1,INSTR(email,'@')-1) AS username, REPLACE(city,'Delhi','New Delhi') AS city_fixed FROM users;

-- Sub query: Stocks priced above average
SELECT symbol, price FROM stocks WHERE price > (SELECT AVG(price) FROM stocks);

-- Nested query (3 levels): Users holding a Banking stock
SELECT name FROM users WHERE user_id IN (SELECT user_id FROM holdings WHERE stock_id IN (SELECT stock_id FROM stocks WHERE sector_id = (SELECT sector_id FROM sectors WHERE sector_name='Banking')));

-- Correlated sub query: Biggest buyer
SELECT name FROM users u WHERE (SELECT SUM(qty*price) FROM orders o WHERE o.user_id=u.user_id AND o.side='BUY') = (SELECT MAX(t) FROM (SELECT SUM(qty*price) AS t FROM orders WHERE side='BUY' GROUP BY user_id));

-- INNER JOIN: Order book
SELECT o.order_id, u.name, s.symbol, o.side, o.qty, o.price FROM orders o INNER JOIN users u ON u.user_id=o.user_id INNER JOIN stocks s ON s.stock_id=o.stock_id ORDER BY o.order_id;

-- LEFT JOIN: Orders per user (incl. inactive)
SELECT u.name, COUNT(o.order_id) AS total_orders FROM users u LEFT JOIN orders o ON o.user_id=u.user_id GROUP BY u.name ORDER BY total_orders DESC;

-- RIGHT JOIN: Stocks never traded
SELECT s.symbol, s.company FROM orders o RIGHT JOIN stocks s ON s.stock_id=o.stock_id WHERE o.order_id IS NULL;

-- SELF JOIN: Who referred whom
SELECT u.name AS user_name, r.name AS referred_by FROM users u LEFT JOIN users r ON u.referred_by=r.user_id ORDER BY u.user_id;

-- JOIN with conditions: Sector buy turnover > 50,000
SELECT sc.sector_name, SUM(o.qty*o.price) AS buy_turnover FROM orders o JOIN stocks s ON s.stock_id=o.stock_id JOIN sectors sc ON sc.sector_id=s.sector_id WHERE o.side='BUY' GROUP BY sc.sector_name HAVING SUM(o.qty*o.price) > 50000;

-- VIEW: Portfolio view
SELECT name, symbol, qty, avg_price, ltp, current_value, pnl FROM v_portfolio ORDER BY name;
