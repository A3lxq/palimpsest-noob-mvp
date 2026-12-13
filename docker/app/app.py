#!/usr/bin/env python3
"""Palimpsest Retail -- Build One: The MVP. Flask app, flags substituted
in from the environment at startup via flags/generate_flags.py (copied
in alongside this file by the Dockerfile)."""
import os
import sys
from pathlib import Path

from flask import Flask, Response, abort, render_template

sys.path.insert(0, "/opt")
from generate_flags import flag_for  # noqa: E402

CTF_SECRET = os.environ.get("CTF_SECRET")
if not CTF_SECRET:
    print("CTF_SECRET must be set", file=sys.stderr)
    sys.exit(1)


def flag(n: int) -> str:
    return flag_for(n, CTF_SECRET)


PUBLIC_ROOT = Path("/srv/public").resolve()

app = Flask(__name__)

PRODUCTS = [
    {"id": 1, "name": "Driftwood Desk Lamp", "price": "24.00"},
    {"id": 2, "name": "Palimpsest Tote Bag", "price": "12.00"},
    {"id": 3, "name": "Refurbished Keyboard", "price": "38.00"},
]

ORDERS = {
    1001: {"customer": "A. Rourke", "item": "Driftwood Desk Lamp",
           "notes": "Shipped late, customer was annoyed but let it go."},
    1002: {"customer": "You (demo account)", "item": "Palimpsest Tote Bag",
           "notes": "This is your own order -- nothing interesting here."},
    1003: {"customer": "J. Okonkwo", "item": "Refurbished Keyboard",
           "notes": "Asked for a refund, never followed up."},
    1004: {"customer": "P. Santos", "item": "Driftwood Desk Lamp",
           "notes": f"Couldn't remember my password so support reset it to 'TempReset2023' over chat. Flag: {flag(4)}"},
    1005: {"customer": "L. Fennimore", "item": "Palimpsest Tote Bag",
           "notes": "Wrong size sent, replacement issued."},
}

ACCOUNTS = {
    1: {"name": "ops (internal)", "role": "staff",
        "bio": (f"Internal ops account, not a real customer. SSH is still open on this box for "
                f"quick fixes -- user 'deploy', same password as the old backup script "
                f"(never rotated since the 2017 launch). Flag: {flag(5)}")},
    1002: {"name": "Demo Customer", "role": "customer", "bio": "Just here to buy a lamp."},
    1003: {"name": "J. Okonkwo", "role": "customer", "bio": "Customer since 2019."},
}


@app.route("/")
def index():
    return render_template("index.html", products=PRODUCTS, recon_flag=flag(1))


@app.route("/changelog")
def changelog():
    return render_template("changelog.html")


@app.route("/api/orders/<int:order_id>")
def order_detail(order_id):
    order = ORDERS.get(order_id)
    if order is None:
        abort(404)
    # No ownership check at all -- any order ID returns that order's full
    # detail, regardless of who's "logged in" (there's no real session
    # here; the demo account is just cosmetic framing for order 1002).
    return order


@app.route("/account/<int:account_id>")
def account_profile(account_id):
    account = ACCOUNTS.get(account_id)
    if account is None:
        abort(404)
    # Same bug as /api/orders/<id> -- no check that the requested id
    # belongs to whoever's asking.
    return render_template("account.html", account=account)


@app.route("/robots.txt")
def robots():
    return Response("User-agent: *\nDisallow: /legacy-admin/\nDisallow: /.git/\n",
                     mimetype="text/plain")


@app.route("/<path:filepath>")
def public_static(filepath):
    # The MVP's own webroot was deployed as a straight directory copy --
    # whatever's on disk under /srv/public gets served, dotfiles and
    # old backups included. That's the bug: nobody excluded .git/ or
    # legacy-admin/ from what the web server hands out.
    target = (PUBLIC_ROOT / filepath).resolve()
    if PUBLIC_ROOT not in target.parents and target != PUBLIC_ROOT:
        abort(403)
    if not target.is_file():
        abort(404)
    return target.read_bytes(), 200, {"Content-Type": "application/octet-stream"}


if __name__ == "__main__":
    app.run(host="0.0.0.0", port=5000)
