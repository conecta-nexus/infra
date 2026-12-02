#!/usr/bin/env python3
"""Generate an ADR-002 2048-bit RSA keypair and signed INTERNAL_SERVICE_TOKEN."""

from __future__ import annotations

from datetime import UTC, datetime, timedelta
import json
import sys
import uuid

import jwt
from cryptography.hazmat.primitives import serialization
from cryptography.hazmat.primitives.asymmetric import rsa


def generate_bundle(days_valid: int = 90) -> dict[str, str]:
    private_key = rsa.generate_private_key(public_exponent=65537, key_size=2048)
    private_pem = private_key.private_bytes(
        encoding=serialization.Encoding.PEM,
        format=serialization.PrivateFormat.PKCS8,
        encryption_algorithm=serialization.NoEncryption(),
    ).decode("utf-8")
    public_pem = private_key.public_key().public_bytes(
        encoding=serialization.Encoding.PEM,
        format=serialization.PublicFormat.SubjectPublicKeyInfo,
    ).decode("utf-8")

    now = datetime.now(UTC)
    payload = {
        "iss": "https://auth.conectanexus.ufps.edu.co",
        "aud": ["conecta-nexus-services"],
        "sub": "00000000-0000-0000-0000-000000000001",
        "email": "internal-application@conectanexus.ufps.edu.co",
        "role": "SERVICE",
        "scope": "internal:service profile:read_internal profile:read_all",
        "type": "access",
        "is_active": True,
        "iat": int(now.timestamp()),
        "nbf": int(now.timestamp()),
        "exp": int((now + timedelta(days=days_valid)).timestamp()),
        "jti": str(uuid.uuid4()),
    }
    token = jwt.encode(payload, private_pem, algorithm="RS256")
    return {
        "jwt_private_key": private_pem,
        "jwt_public_key": public_pem,
        "internal_service_token": token,
    }


def main() -> int:
    days = int(sys.argv[1]) if len(sys.argv) > 1 else 90
    print(json.dumps(generate_bundle(days_valid=days), indent=2))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
