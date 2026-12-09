"""iOS HTTPS purchase verifier. Deploy separately; Android uses Google Play directly."""
import os
from functools import lru_cache
from pathlib import Path

import requests
from appstoreserverlibrary.models.Environment import Environment
from appstoreserverlibrary.signed_data_verifier import (
    SignedDataVerifier,
    VerificationException,
)
from flask import Flask, jsonify, request

app = Flask(__name__)
app.config["MAX_CONTENT_LENGTH"] = 128 * 1024
PRODUCT = "premium_lifetime"
APPLE_ID = "com.sugardev.pyramidCubeSolver"


@lru_cache(maxsize=2)
def apple_verifier(environment):
    roots = [Path(p).read_bytes() for p in os.environ["APPLE_ROOT_CERT_PATHS"].split(os.pathsep)]
    app_id = int(os.environ["APPLE_APP_ID"]) if environment == Environment.PRODUCTION else None
    return SignedDataVerifier(roots, True, environment, APPLE_ID, app_id)


def apple_valid(proof, transaction_id):
    if proof.count(".") == 2:
        environments = [Environment.PRODUCTION]
        if os.environ.get("ALLOW_APPLE_SANDBOX") == "1":
            environments.append(Environment.SANDBOX)
        for environment in environments:
            try:
                data = apple_verifier(environment).verify_and_decode_signed_transaction(proof)
            except VerificationException:
                continue
            return (
                data.productId == PRODUCT
                and data.revocationDate is None
                and transaction_id in (data.transactionId, data.originalTransactionId)
            )
        return False
    # Older iOS versions use StoreKit 1 receipts instead of signed transactions.
    body = {"receipt-data": proof, "exclude-old-transactions": False}
    response = requests.post("https://buy.itunes.apple.com/verifyReceipt", json=body, timeout=8)
    response.raise_for_status()
    data = response.json()
    if data.get("status") == 21007 and os.environ.get("ALLOW_APPLE_SANDBOX") == "1":
        response = requests.post("https://sandbox.itunes.apple.com/verifyReceipt", json=body, timeout=8)
        response.raise_for_status()
        data = response.json()
    receipt = data.get("receipt", {})
    return data.get("status") == 0 and receipt.get("bundle_id") == APPLE_ID and any(
        item.get("product_id") == PRODUCT
        and transaction_id in (item.get("transaction_id"), item.get("original_transaction_id"))
        and not item.get("cancellation_date")
        and not item.get("cancellation_date_ms")
        for item in receipt.get("in_app", [])
    )


@app.post("/verify")
def verify():
    body = request.get_json(silent=True)
    if not isinstance(body, dict) or body.get("productId") != PRODUCT:
        return jsonify(valid=False), 400
    store, proof, transaction_id = body.get("store"), body.get("proof"), body.get("transactionId")
    if not isinstance(proof, str) or not proof:
        return jsonify(valid=False), 400
    try:
        if store == "apple" and isinstance(transaction_id, str) and transaction_id:
            return jsonify(valid=apple_valid(proof, transaction_id))
    except Exception:
        # Do not log receipt content or error URLs containing purchase tokens.
        return jsonify(error="verification_unavailable"), 503
    return jsonify(valid=False), 400
