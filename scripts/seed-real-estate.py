#!/usr/bin/env python3
"""Generate sample data for the real-estate API's database (fbmcp_crud_real_estate).
Used by reset-and-ingest.sh for the real-estate stack.

Usage: seed-real-estate.py <seed.sql> <owner-id> [<owner-id> ...]

Each owner id is a Keycloak subject. The SQL empties the houses, bookings,
maintenance and ledger tables, then gives every owner the same sample portfolio:
five houses in four cities, a year of bookings, a tenant in each long let, maintenance tasks and money in and out.
Dates are relative to today, so there are always past stays, stays to come,
done tasks and tasks due.

The houses are in Dubai, Abu Dhabi, Athens and Thessaloniki, each in its own
currency. No house is connected to the booking platforms: that is done in the
portal. A house that was connected before a reset stays in Channex, unused.
"""

import random
import sys
import uuid
from datetime import date, datetime, timedelta, timezone
from pathlib import Path

seed_path = Path(sys.argv[1])
owners = sys.argv[2:]
if not owners:
    sys.exit("seed-real-estate.py: at least one owner id is needed")

TODAY = date.today()
NOW = datetime.now(timezone.utc).isoformat()
# A fixed seed: every reset gives the same portfolio (moved to today's dates).
RNG = random.Random(20261214)

HOUSES = [
    # "money" is what a pound's worth of small costs (cleaning, repairs, energy) comes to in the house's currency.
    {
        "name": "Dubai Marina apartment",
        "address": "Marina Walk",
        "postcode": "",
        "neighbourhood": "Dubai Marina",
        "city": "Dubai",
        "country": "United Arab Emirates",
        "place_id": "dubai/marsa-dubai",
        "currency": "AED",
        "money": 4.5,
        "time_zone": "Asia/Dubai",
        "type": "Flat",
        "tenure": "Freehold",
        "bedrooms": 2,
        "bathrooms": 2,
        "square_feet": 1180,
        "year_built": 2012,
        "purchase_price": 2150000,
        "purchase_years_ago": 6,
        "rental_mode": "ShortLet",
        "nightly_rate": 750,
        "monthly_rent": None,
        "max_guests": 4,
        "min_nights": 2,
        "contact_phone": "+971 4 000 0001",
        "mortgage": 8600,
        "service_charge": 1100,
        "insurance": 170,
        "notes": "High floor with a view of the marina. Keys at the reception.",
    },
    {
        "name": "Thessaloniki seafront studio",
        "address": "Leoforos Nikis",
        "postcode": "546 24",
        "neighbourhood": "Ladadika",
        "city": "Thessaloniki",
        "country": "Greece",
        "place_id": "thessaloniki/ladadika",
        "currency": "EUR",
        "money": 0.7,
        "time_zone": "Europe/Athens",
        "type": "Flat",
        "tenure": "Freehold",
        "bedrooms": 1,
        "bathrooms": 1,
        "square_feet": 430,
        "year_built": 1974,
        "purchase_price": 135000,
        "purchase_years_ago": 4,
        "rental_mode": "ShortLet",
        "nightly_rate": 75,
        "monthly_rent": None,
        "max_guests": 2,
        "min_nights": None,
        "contact_phone": "+30 2310 000001",
        "mortgage": 480,
        "service_charge": 45,
        "insurance": 15,
        "notes": "Sea view. Busy in summer and during the September trade fair.",
    },
    {
        "name": "Koukaki townhouse",
        "address": "Veikou",
        "postcode": "117 41",
        "neighbourhood": "Koukaki",
        "city": "Athens",
        "country": "Greece",
        "place_id": "athens/koukaki",
        "currency": "EUR",
        "money": 1.05,
        "time_zone": "Europe/Athens",
        "type": "Townhouse",
        "tenure": "Freehold",
        "bedrooms": 3,
        "bathrooms": 2,
        "square_feet": 1150,
        "year_built": 1936,
        "purchase_price": 395000,
        "purchase_years_ago": 3,
        "rental_mode": "ShortLet",
        "nightly_rate": 140,
        "monthly_rent": None,
        "max_guests": 6,
        "min_nights": 2,
        "contact_phone": "+30 210 000 0001",
        "mortgage": 1320,
        "service_charge": 0,
        "insurance": 45,
        "notes": "Listed building near the Acropolis: repairs need consent.",
    },
    {
        "name": "Yas Island townhouse",
        "address": "Yas Island",
        "postcode": "",
        "neighbourhood": "Yas Island",
        "city": "Abu Dhabi",
        "country": "United Arab Emirates",
        "place_id": None,
        "currency": "AED",
        "money": 4.5,
        "time_zone": "Asia/Dubai",
        "type": "Townhouse",
        "tenure": "Freehold",
        "bedrooms": 3,
        "bathrooms": 3,
        "square_feet": 2050,
        "year_built": 2017,
        "purchase_price": 2900000,
        "purchase_years_ago": 8,
        "rental_mode": "LongLet",
        "nightly_rate": None,
        "monthly_rent": 14000,
        "max_guests": 6,
        "min_nights": None,
        "contact_phone": "+971 2 000 0001",
        "mortgage": 10500,
        "service_charge": 0,
        "insurance": 230,
        "notes": "Let to a family on a two-year tenancy.",
        "tenant": ("Omar Haddad", 14, 24),
    },
    {
        "name": "Gazi loft",
        "address": "Persefonis",
        "postcode": "118 54",
        "neighbourhood": "Gazi",
        "city": "Athens",
        "country": "Greece",
        "place_id": "athens/gazi",
        "currency": "EUR",
        "money": 1.0,
        "time_zone": "Europe/Athens",
        "type": "Flat",
        "tenure": "Freehold",
        "bedrooms": 2,
        "bathrooms": 2,
        "square_feet": 910,
        "year_built": 1968,
        "purchase_price": 230000,
        "purchase_years_ago": 2,
        "rental_mode": "LongLet",
        "nightly_rate": None,
        "monthly_rent": 1050,
        "max_guests": 4,
        "min_nights": None,
        "contact_phone": "+30 210 000 0002",
        "mortgage": 690,
        "service_charge": 70,
        "insurance": 28,
        "notes": "Converted workshop. Tenant pays the bills.",
        # (name, months since they moved in, how many months are agreed; None: no end)
        "tenant": ("Eleni Markou", 19, None),
    },
]

GUESTS = [
    "Amelia Hughes",
    "Oliver Bennett",
    "Sofia Rossi",
    "Lucas Martin",
    "Hannah Schmidt",
    "Noah Clarke",
    "Isla Murphy",
    "Mateo Garcia",
    "Emma Johansson",
    "Liam O'Connor",
    "Chloe Dubois",
    "Arjun Patel",
    "Grace Wilson",
    "Yuki Tanaka",
    "Ethan Brooks",
    "Maya Cohen",
    "Leo Fischer",
    "Ava Thompson",
    "Daniel Kim",
    "Zara Ahmed",
    "Jack Robinson",
    "Elena Popescu",
    "Samuel Evans",
    "Freya Nielsen",
]

# Share of nights booked, by month: a seaside and city pattern, busier in summer.
SEASON = {
    1: 0.45,
    2: 0.5,
    3: 0.6,
    4: 0.7,
    5: 0.75,
    6: 0.85,
    7: 0.92,
    8: 0.95,
    9: 0.8,
    10: 0.65,
    11: 0.5,
    12: 0.6,
}
# Nightly price by month, against the house's usual rate.
PRICE = {
    1: 0.85,
    2: 0.85,
    3: 0.95,
    4: 1.0,
    5: 1.05,
    6: 1.15,
    7: 1.3,
    8: 1.35,
    9: 1.1,
    10: 1.0,
    11: 0.9,
    12: 1.15,
}
# Platform fee, as a share of what the guest paid.
CHANNEL_FEE = {"Airbnb": 0.15, "Booking": 0.17, "Direct": 0.0}
CHANNELS = ["Airbnb"] * 6 + ["Booking"] * 4 + ["Direct"] * 2
CLEANING_FEE = 45

# (title, category, priority, recurrence, vendor, estimate)
TASKS = [
    ("Gas safety check", "Safety", "High", "Yearly", "Climate Comfort Services", 85),
    ("Deep clean after season", "Cleaning", "Normal", "Quarterly", "Sparkle Cleaning", 160),
    (
        "Heating and cooling service",
        "Inspection",
        "Normal",
        "Yearly",
        "Climate Comfort Services",
        120,
    ),
    ("Replace kitchen tap", "Repair", "Normal", "None", "City Plumbing", 140),
    ("Smoke alarm test", "Safety", "Normal", "Monthly", None, 0),
    ("Repaint hallway", "Renovation", "Low", "None", "Fresh Coat Decorators", 650),
    ("Gutter clearing", "Garden", "Low", "Yearly", "High Reach Services", 95),
    ("Fix leaking shower seal", "Repair", "High", "None", "City Plumbing", 110),
    ("Electrical safety check", "Inspection", "High", "None", "Spark Electrical", 180),
    ("Replace broken window latch", "Repair", "Urgent", "None", "Handy Andy Repairs", 60),
]


def sql(v):
    if v is None:
        return "NULL"
    if isinstance(v, bool):
        return "true" if v else "false"
    if isinstance(v, (int, float)):
        return f"{v:.2f}" if isinstance(v, float) else str(v)
    return "'" + str(v).replace("'", "''") + "'"


def months_back(n):
    """The first day of each of the last n months, oldest first, ending with this month."""
    y, m = TODAY.year, TODAY.month
    out = []
    for _ in range(n):
        out.append(date(y, m, 1))
        m -= 1
        if m == 0:
            y, m = y - 1, 12
    return list(reversed(out))


def add_months(d, n):
    m = d.month - 1 + n
    y = d.year + m // 12
    m = m % 12 + 1
    return date(y, m, min(d.day, 28))


lines = [
    "-- Sample data for the real-estate API. Generated by seed-real-estate.py.",
    "BEGIN;",
    "TRUNCATE channel_requests, channel_accounts, channel_changes, channel_links, night_prices, tenancies, bookings, maintenance_tasks, ledger_entries, houses;",
]


def insert(table, row):
    cols = ", ".join(row)
    vals = ", ".join(sql(v) for v in row.values())
    lines.append(f"INSERT INTO {table} ({cols}) VALUES ({vals});")


def ledger(house_id, d, kind, category, amount, description, task_id=None, tenancy_id=None):
    if d > TODAY:
        return  # money only moves on days that have passed
    insert(
        "ledger_entries",
        {
            "id": str(uuid.UUID(int=RNG.getrandbits(128), version=4)),
            "house_id": house_id,
            "date": d.isoformat(),
            "kind": kind,
            "category": category,
            "amount": round(float(amount), 2),
            "description": description,
            "maintenance_task_id": task_id,
            "created_at": NOW,
            "updated_at": NOW,
            # A rent of a tenancy says which month it pays.
            "tenancy_id": tenancy_id,
            "rent_month": d.replace(day=1).isoformat() if tenancy_id else None,
        },
    )


def new_id():
    return str(uuid.UUID(int=RNG.getrandbits(128), version=4))


for owner in owners:
    for h in HOUSES:
        hid = new_id()
        money = h["money"]
        purchased = date(
            TODAY.year - h["purchase_years_ago"], RNG.randint(1, 12), RNG.randint(1, 28)
        )
        insert(
            "houses",
            {
                "id": hid,
                "owner_id": owner,
                "name": h["name"],
                "address": f"{h['address']}, {h['city']}",
                "postcode": h["postcode"],
                "type": h["type"],
                "tenure": h["tenure"],
                "bedrooms": h["bedrooms"],
                "purchase_price": float(h["purchase_price"]),
                "purchase_date": purchased.isoformat(),
                "rental_mode": h["rental_mode"],
                "nightly_rate": float(h["nightly_rate"]) if h["nightly_rate"] else None,
                "monthly_rent": float(h["monthly_rent"]) if h["monthly_rent"] else None,
                "neighbourhood": h["neighbourhood"],
                "city": h["city"],
                "country": h["country"],
                "place_id": h["place_id"],
                "currency": h["currency"],
                "bathrooms": h["bathrooms"],
                "square_feet": h["square_feet"],
                "size_unit": "SquareMetres" if h["currency"] == "EUR" else "SquareFeet",
                "year_built": h["year_built"],
                "max_guests": h["max_guests"],
                "min_nights": h["min_nights"],
                "time_zone": h["time_zone"],
                "contact_email": "stays@example.com",
                "contact_phone": h["contact_phone"],
                "notes": h["notes"],
                "archived": False,
                "created_at": NOW,
                "updated_at": NOW,
            },
        )
        # Bookings: back to the same month last year, and about six weeks ahead.
        if h["rental_mode"] == "ShortLet":
            day = date(TODAY.year - 1, TODAY.month, 1)
            horizon = TODAY + timedelta(days=45)
            while day < horizon:
                ahead = day > TODAY
                # Fewer stays are booked yet the further ahead they are.
                busy = SEASON[day.month] * (0.55 if ahead else 1.0)
                if RNG.random() > busy:
                    day += timedelta(days=RNG.randint(1, 4))
                    continue
                nights = RNG.choice([2, 2, 3, 3, 3, 4, 5, 7])
                check_out = day + timedelta(days=nights)
                channel = RNG.choice(CHANNELS)
                rate = h["nightly_rate"] * PRICE[day.month] * RNG.uniform(0.95, 1.08)
                gross = round(rate * nights + CLEANING_FEE * money, 2)
                fees = round(gross * CHANNEL_FEE[channel] + CLEANING_FEE * money, 2)
                roll = RNG.random()
                if ahead and roll < 0.12:
                    status = "Tentative"
                elif roll > 0.95:
                    status = "Cancelled"
                else:
                    status = "Confirmed"
                insert(
                    "bookings",
                    {
                        "id": new_id(),
                        "house_id": hid,
                        "guest_name": RNG.choice(GUESTS),
                        "check_in": day.isoformat(),
                        "check_out": check_out.isoformat(),
                        "guests": RNG.randint(1, h["bedrooms"] * 2),
                        "channel": channel,
                        "gross_amount": gross,
                        "fees": fees,
                        "status": status,
                        "notes": "Late check-in" if RNG.random() < 0.08 else None,
                        "created_at": NOW,
                        "updated_at": NOW,
                    },
                )
                # A cancelled stay frees its dates; the next one may start the same day.
                day = check_out if status != "Cancelled" else day + timedelta(days=1)
                day += timedelta(days=RNG.choice([0, 0, 1, 1, 2, 3]))

        # The tenant of a long let. It counts as entered a year ago, so every rent since then is listed as paid.
        tenancy = None
        if h.get("tenant"):
            name, since, months = h["tenant"]
            start = add_months(TODAY.replace(day=1), -since)
            entered = datetime.combine(
                months_back(12)[0], datetime.min.time(), timezone.utc
            ).isoformat()
            tenancy = new_id()
            insert(
                "tenancies",
                {
                    "id": tenancy,
                    "house_id": hid,
                    "tenant_name": name,
                    "starts_on": start.isoformat(),
                    "ends_on": add_months(start, months).isoformat() if months else None,
                    "monthly_rent": h["monthly_rent"],
                    "deposit": h["monthly_rent"] * 2,
                    "rent_day": 1,
                    "notes": None,
                    "created_at": entered,
                    "updated_at": entered,
                },
            )

        # Money in and out, a year back. Booking payouts are income by themselves, so no ledger rows for them.
        for month in months_back(12):
            due = month.replace(day=1)
            if due > TODAY:
                continue
            if h["monthly_rent"]:
                ledger(
                    hid,
                    due,
                    "Income",
                    "Rent",
                    h["monthly_rent"],
                    f"Rent of {h['tenant'][0]}, {due:%B %Y}" if tenancy else f"Rent {due:%B %Y}",
                    None,
                    tenancy,
                )
                ledger(
                    hid,
                    due + timedelta(days=4),
                    "Expense",
                    "Management",
                    round(h["monthly_rent"] * 0.1, 2),
                    "Letting agent 10%",
                )
            ledger(
                hid, due.replace(day=5), "Expense", "Mortgage", h["mortgage"], "Mortgage payment"
            )
            ledger(
                hid,
                due.replace(day=12),
                "Expense",
                "Insurance",
                h["insurance"],
                "Landlord insurance",
            )
            if h["rental_mode"] == "ShortLet":
                ledger(
                    hid,
                    due.replace(day=20),
                    "Expense",
                    "Utilities",
                    round(RNG.uniform(85, 190) * money, 2),
                    "Energy, water and broadband",
                )
            if h["service_charge"] and month.month in (1, 4, 7, 10):
                ledger(
                    hid,
                    due.replace(day=8),
                    "Expense",
                    "Other",
                    h["service_charge"] * 3,
                    "Quarterly service charge",
                )
        tax_day = date(TODAY.year if TODAY >= date(TODAY.year, 1, 31) else TODAY.year - 1, 1, 31)
        ledger(
            hid, tax_day, "Expense", "Tax", round(RNG.uniform(900, 2600) * money, 2), "Property tax"
        )
        if h["rental_mode"] == "ShortLet":
            ledger(
                hid,
                TODAY - timedelta(days=RNG.randint(60, 200)),
                "Expense",
                "Furnishing",
                round(RNG.uniform(180, 650) * money, 2),
                "New bedding and towels",
            )

        # Maintenance: some done (with their cost in the ledger), some under way, some due, one overdue.
        for title, category, priority, recurrence, vendor, estimate in RNG.sample(TASKS, 6):
            tid = new_id()
            estimate = round(estimate * money)
            pick = RNG.random()
            completed = None
            actual = None
            if pick < 0.45:
                status = "Done"
                due = TODAY - timedelta(days=RNG.randint(20, 300))
                completed = due + timedelta(days=RNG.randint(-3, 5))
                actual = round(estimate * RNG.uniform(0.85, 1.25), 2) if estimate else None
            elif pick < 0.6:
                status = "InProgress"
                due = TODAY + timedelta(days=RNG.randint(-5, 10))
            elif pick < 0.7:
                status = "Planned"
                due = TODAY - timedelta(days=RNG.randint(3, 20))  # overdue
            else:
                status = "Planned"
                due = TODAY + timedelta(days=RNG.randint(7, 120))
            insert(
                "maintenance_tasks",
                {
                    "id": tid,
                    "house_id": hid,
                    "title": title,
                    "category": category,
                    "priority": priority,
                    "due_date": due.isoformat(),
                    "status": status,
                    "vendor": vendor,
                    "estimated_cost": float(estimate) if estimate else None,
                    "actual_cost": actual,
                    "completed_on": completed.isoformat() if completed else None,
                    "recurrence": recurrence,
                    "notes": None,
                    "created_at": NOW,
                    "updated_at": NOW,
                },
            )
            if actual:
                ledger(hid, completed, "Expense", "Maintenance", actual, title, tid)
            # A recurring task that is done already has its next one waiting.
            if status == "Done" and recurrence != "None":
                step = {"Monthly": 1, "Quarterly": 3, "Yearly": 12}[recurrence]
                nxt = add_months(due, step)
                while nxt < TODAY - timedelta(days=10):
                    nxt = add_months(nxt, step)
                insert(
                    "maintenance_tasks",
                    {
                        "id": new_id(),
                        "house_id": hid,
                        "title": title,
                        "category": category,
                        "priority": priority,
                        "due_date": nxt.isoformat(),
                        "status": "Planned",
                        "vendor": vendor,
                        "estimated_cost": float(estimate) if estimate else None,
                        "actual_cost": None,
                        "completed_on": None,
                        "recurrence": recurrence,
                        "notes": None,
                        "created_at": NOW,
                        "updated_at": NOW,
                    },
                )

lines.append("COMMIT;")

seed_path.write_text("\n".join(lines) + "\n")
