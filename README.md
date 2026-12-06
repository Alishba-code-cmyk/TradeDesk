# TradeDesk - Stock Trading Platform (DBMS project)
- `python app.py` -> GUI (Tkinter + SQLite, nothing to install). Creates tradedesk.db on first run (delete it to reset).
- `sql/` -> run in Oracle (SQL*Plus / Live SQL): 01_ddl_dml.sql, 02_queries.sql, 03_plsql_oracle.sql
- The GUI runs on SQLite, so the PL/SQL function/procedure/cursor are mirrored in db.py; triggers are native SQLite triggers.
- RIGHT JOIN needs SQLite 3.39+ (Python 3.11+).
