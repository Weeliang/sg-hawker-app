import sqlite3
conn = sqlite3.connect("hawker.db")

print("Cuisine distribution in stalls:")
rows = conn.execute(
    "SELECT cuisine_type, COUNT(*) FROM stalls GROUP BY cuisine_type ORDER BY COUNT(*) DESC LIMIT 15"
).fetchall()
for r in rows:
    print(f"  {str(r[0]):35} {r[1]}")

print("\nNon-canonical cuisine values (OSM raw):")
canonical = {"CHINESE_HOKKIEN","CHINESE_CANTONESE","CHINESE_TEOCHEW","CHINESE_HAINANESE",
             "CHINESE_MIXED","MALAY","INDIAN_NORTH","INDIAN_SOUTH","INDIAN_MIXED",
             "WESTERN","JAPANESE","KOREAN","SEAFOOD","VEGETARIAN","DRINKS_AND_DESSERTS","MIXED"}
rows2 = conn.execute(
    "SELECT DISTINCT cuisine_type FROM stalls WHERE cuisine_type IS NOT NULL"
).fetchall()
for r in rows2:
    if r[0] not in canonical:
        print(f"  '{r[0]}'")

total = conn.execute("SELECT COUNT(*) FROM stalls").fetchone()[0]
no_cuisine = conn.execute("SELECT COUNT(*) FROM stalls WHERE cuisine_type IS NULL").fetchone()[0]
no_hours = conn.execute("SELECT COUNT(*) FROM stalls WHERE opening_hours IS NULL").fetchone()[0]
print(f"\nTotal stalls: {total}")
print(f"Without cuisine: {no_cuisine} ({no_cuisine/total*100:.1f}%)")
print(f"Without hours:   {no_hours} ({no_hours/total*100:.1f}%)")
conn.close()
