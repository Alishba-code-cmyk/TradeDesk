"""TradeDesk - Stock Trading Platform (DBMS project). Run: python app.py  (needs only Python 3.8+ with Tkinter)"""
import tkinter as tk
from tkinter import ttk, messagebox
import db
from queries import Q

c = db.connect("tradedesk.db")
root = tk.Tk(); root.title("TradeDesk - Stock Trading Platform"); root.geometry("980x600")
nb = ttk.Notebook(root); nb.pack(fill="both", expand=True, padx=8, pady=8)

def table(parent, cols, h=12):
    t = ttk.Treeview(parent, columns=cols, show="headings", height=h)
    for col in cols: t.heading(col, text=col); t.column(col, width=110, anchor="center")
    t.pack(fill="both", expand=True, pady=4); return t
def fill(t, cols, rows):
    t["columns"] = cols
    for col in cols: t.heading(col, text=col); t.column(col, width=110, anchor="center")
    t.delete(*t.get_children())
    for r in rows: t.insert("", "end", values=r)
def users(): return [f"{r[0]} - {r[1]}" for r in c.execute("SELECT user_id,name FROM users ORDER BY user_id")]
def symbols(): return [r[0] for r in c.execute("SELECT symbol FROM stocks ORDER BY symbol")]
def uid(box): return int(box.get().split(" - ")[0])

# ---- Market tab
m = ttk.Frame(nb, padding=8); nb.add(m, text="Market")
mt = table(m, ("Symbol","Company","Sector","Price"))
bar = ttk.Frame(m); bar.pack(fill="x")
msym = ttk.Combobox(bar, values=symbols(), width=12, state="readonly"); msym.pack(side="left", padx=4)
mpx = ttk.Entry(bar, width=10); mpx.pack(side="left", padx=4)
def load_market():
    fill(mt, ("Symbol","Company","Sector","Price"), c.execute("SELECT s.symbol,s.company,sc.sector_name,s.price FROM stocks s JOIN sectors sc ON sc.sector_id=s.sector_id ORDER BY s.symbol"))
    msym["values"] = symbols()
def set_price():
    try: db.update_price(c, msym.get(), float(mpx.get())); load_market(); load_audit()
    except Exception as e: messagebox.showerror("Error", str(e))
ttk.Button(bar, text="Update price (fires audit trigger)", command=set_price).pack(side="left", padx=4)

# ---- Trade tab
t = ttk.Frame(nb, padding=12); nb.add(t, text="Trade")
tu = ttk.Combobox(t, values=users(), width=28, state="readonly"); tsy = ttk.Combobox(t, values=symbols(), width=14, state="readonly")
ts = ttk.Combobox(t, values=["BUY","SELL"], width=8, state="readonly"); tq = ttk.Entry(t, width=10)
for i,(lbl,w) in enumerate([("User",tu),("Symbol",tsy),("Side",ts),("Quantity",tq)]):
    ttk.Label(t, text=lbl).grid(row=i, column=0, sticky="w", pady=4); w.grid(row=i, column=1, padx=8, sticky="w")
tu.current(0); tsy.current(0); ts.current(0)
tmsg = ttk.Label(t, text="", foreground="#0a5"); tmsg.grid(row=5, column=0, columnspan=3, pady=8, sticky="w")
def trade():
    try:
        oid = db.place_order(c, uid(tu), tsy.get(), ts.get(), int(tq.get()))
        tmsg.config(text=f"Order #{oid} executed (COMMIT)", foreground="#0a5")
    except Exception as e:
        tmsg.config(text=f"Order rejected (ROLLBACK TO SAVEPOINT): {e}", foreground="#c22")
    refresh_all()
ttk.Button(t, text="Place order", command=trade).grid(row=4, column=1, sticky="w", pady=8)

# ---- Portfolio tab
p = ttk.Frame(nb, padding=8); nb.add(p, text="Portfolio")
pu = ttk.Combobox(p, values=users(), width=28, state="readonly"); pu.current(0); pu.pack(anchor="w")
pc = ("symbol","qty","avg_price","ltp","current_value","pnl"); pt = table(p, pc, 6)
pval = ttk.Label(p, font=("Segoe UI", 11, "bold")); pval.pack(anchor="w")
pst = tk.Text(p, height=7, font=("Consolas", 10)); pst.pack(fill="x")
def load_portfolio(*_):
    i = uid(pu)
    fill(pt, pc, c.execute("SELECT symbol,qty,avg_price,ltp,current_value,pnl FROM v_portfolio WHERE user_id=?", (i,)))
    bal = c.execute("SELECT balance FROM users WHERE user_id=?", (i,)).fetchone()[0]
    pval.config(text=f"Portfolio value (function): {db.portfolio_value(c,i):,.2f}    Cash balance: {bal:,.2f}")
    pst.delete("1.0","end"); pst.insert("end", "Trade statement (cursor loop)\n" + "\n".join(db.statement(c,i)))
pu.bind("<<ComboboxSelected>>", load_portfolio)

# ---- Query Lab
q = ttk.Frame(nb, padding=8); nb.add(q, text="Query Lab")
ql = tk.Listbox(q, height=5, exportselection=False); ql.pack(fill="x")
for ttl,k,_ in Q: ql.insert("end", f"{k}  |  {ttl}")
qs = tk.Text(q, height=4, font=("Consolas", 10), wrap="word"); qs.pack(fill="x", pady=4)
qt = table(q, ("result",), 9)
def run(*_):
    sel = ql.curselection()
    if not sel and not qs.get("1.0","end").strip(): return
    if sel: qs.delete("1.0","end"); qs.insert("end", Q[sel[0]][2])
    try:
        cur = c.execute(qs.get("1.0","end").strip()); fill(qt, [d[0] for d in cur.description], cur.fetchall())
    except Exception as e: messagebox.showerror("SQL error", str(e))
ql.bind("<<ListboxSelect>>", run)
ttk.Button(q, text="Run SQL (editable)", command=run).pack(anchor="w")

# ---- Audit tab
a = ttk.Frame(nb, padding=8); nb.add(a, text="Audit log")
at = table(a, ("log_id","stock_id","old_price","new_price","changed_at"), 15)
def load_audit(): fill(at, ("log_id","stock_id","old_price","new_price","changed_at"), c.execute("SELECT * FROM price_audit ORDER BY log_id DESC"))
def refresh_all(): load_market(); load_portfolio(); load_audit()
refresh_all(); root.mainloop()
