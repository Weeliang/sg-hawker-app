import sqlite3
conn = sqlite3.connect("hawker.db")
total = conn.execute("SELECT COUNT(*) FROM hawker_centres").fetchone()[0]
typed = conn.execute("SELECT type_of_centre, COUNT(*) FROM hawker_centres GROUP BY type_of_centre").fetchall()
coord = conn.execute("SELECT COUNT(*) FROM hawker_centres WHERE lat IS NOT NULL").fetchone()[0]
print(f"Total centres: {total}")
print(f"With coordinates: {coord}")
print("By type:", dict(typed))
sample = conn.execute("SELECT name, postal_code, lat, lng, type_of_centre, total_stalls FROM hawker_centres LIMIT 5").fetchall()
print("\nSample:")
for row in sample:
    print(" ", row)
conn.close()
