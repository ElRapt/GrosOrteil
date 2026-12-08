"""Submit the already-verified tag package to the Gros Orteil CurseForge project."""
import http.client
import json
import os
from pathlib import Path
import re
import subprocess
import uuid
import zipfile


HOST = "wow.curseforge.com"
PROJECT_ID = 1491792
RETAIL_VERSION_TYPE_ID = 517
VERSION_CATALOG_LIMIT = 2 * 1024 * 1024
UPLOAD_RESPONSE_LIMIT = 64 * 1024
VERSION_TAG = r"v(?:0|[1-9][0-9]*)(?:\.(?:0|[1-9][0-9]*)){2}"


def build_metadata(tag, toc, changelog=""):
    if not re.fullmatch(VERSION_TAG, tag):
        raise ValueError("Expected a release tag in vX.Y.Z format")
    versions = re.findall(r"^## Version:[ \t]*([^\r\n]+)", toc, re.M)
    if [v.strip() for v in versions] != [tag[1:]]:
        raise ValueError("ZIP TOC version does not match the tag")
    interfaces = re.findall(r"^## Interface:[ \t]*([^\r\n]+)", toc, re.M)
    if len(interfaces) != 1 or not re.fullmatch(r"[1-9][0-9]{4,5}", interfaces[0].strip()):
        raise ValueError("Expected one numeric Retail interface in the ZIP TOC")
    major, tail = divmod(int(interfaces[0]), 10000)
    minor, patch = divmod(tail, 100)
    return f"{major}.{minor}.{patch}", {
        "displayName": f"GrosOrteil {tag}",
        "releaseType": "release",
        "changelogType": "markdown",
        "changelog": changelog.strip() or f"GrosOrteil {tag}.",
    }


def retail_version_id(version, token):
    # This GET only reads CurseForge's WoW version catalog. Reject missing or
    # ambiguous matches rather than claiming support for a different patch.
    connection = http.client.HTTPSConnection(HOST, timeout=30)
    try:
        connection.request("GET", "/api/game/wow/versions", headers={"X-Api-Token": token})
        response = connection.getresponse()
        if response.status != 200:
            raise ValueError(f"CurseForge WoW version catalog returned HTTP {response.status}; no file submitted")
        raw = response.read(VERSION_CATALOG_LIMIT + 1)
    except (OSError, http.client.HTTPException):
        raise ValueError("CurseForge WoW version catalog connection failed; no file submitted") from None
    finally:
        connection.close()
    try:
        entries = json.loads(raw) if len(raw) <= VERSION_CATALOG_LIMIT else None
    except (ValueError, RecursionError):
        entries = None
    if not isinstance(entries, list):
        raise ValueError("Invalid CurseForge WoW version catalog; no file submitted")
    ids = {
        row["id"] for row in entries
        if isinstance(row, dict) and row.get("name") == version
        and row.get("gameVersionTypeID") == RETAIL_VERSION_TYPE_ID
        and type(row.get("id")) is int and row["id"] > 0
    }
    if len(ids) != 1:
        raise ValueError(f"No unique CurseForge Retail version ID for {version}; no file submitted")
    return ids.pop()


def rejection_hint(raw):
    # Never print the remote body, including strings it might echo from the request.
    fallback = "No recognized rejection reason returned"
    try:
        data = json.loads(raw)
        if not isinstance(data, dict):
            return fallback
        message = " ".join(str(data.get(key, "")) for key in ("errorMessage", "message", "error", "errors"))
    except (ValueError, RecursionError):
        return fallback
    for pattern, hint in (
        (r"already exists|already uploaded|duplicate", "Possible duplicate release"),
        (r"game.?versions?|version ids?", "Check the selected game version"),
        (r"relation|dependency|dependencies", "Check addon dependency metadata"),
        (r"api.?token|unauthorized|permission|access denied|forbidden", "Check the author token and project permissions"),
        (r"archive|zip|invalid file", "Check the ZIP and package structure"),
    ):
        if re.search(pattern, message, re.I):
            return hint
    return fallback


def upload(zip_path, metadata, token):
    # A single POST to a fixed host: no redirect, automatic retry or exposed response body.
    boundary = uuid.uuid4().hex
    data = (
        f'--{boundary}\r\nContent-Disposition: form-data; name="metadata"\r\n'
        '\r\n'
    ).encode() + json.dumps(metadata).encode() + (
        f'\r\n--{boundary}\r\nContent-Disposition: form-data; name="file"; filename="{zip_path.name}"\r\n'
        'Content-Type: application/zip\r\n\r\n'
    ).encode() + zip_path.read_bytes() + f"\r\n--{boundary}--\r\n".encode()
    connection = http.client.HTTPSConnection(HOST, timeout=60)
    try:
        connection.request("POST", f"/api/projects/{PROJECT_ID}/upload-file", body=data, headers={
            "X-Api-Token": token,
            "Content-Type": f"multipart/form-data; boundary={boundary}",
        })
        response = connection.getresponse()
        raw = response.read(UPLOAD_RESPONSE_LIMIT)
        if not 200 <= response.status < 300:
            raise ValueError(f"CurseForge rejected the upload (HTTP {response.status}). {rejection_hint(raw)}")
        try:
            file_id = json.loads(raw)["id"]
        except (ValueError, KeyError, TypeError, RecursionError):
            raise ValueError("CurseForge did not return a usable file ID") from None
        if type(file_id) is not int or file_id <= 0:
            raise ValueError("CurseForge did not return a usable file ID")
        return file_id
    except (OSError, http.client.HTTPException):
        raise ValueError("CurseForge upload connection failed") from None
    finally:
        connection.close()


def main():
    if os.environ.get("GITHUB_EVENT_NAME") != "push" or os.environ.get("GITHUB_REF_TYPE") != "tag":
        raise SystemExit("CurseForge submission requires a version tag push.")
    tag = os.environ.get("GITHUB_REF_NAME", "")
    if not re.fullmatch(VERSION_TAG, tag):
        raise SystemExit("CurseForge submission requires a vX.Y.Z tag.")
    token = os.environ.get("CURSEFORGE_API_TOKEN", "").strip()
    if not token:
        print("CurseForge submission skipped: CURSEFORGE_API_TOKEN is not configured.")
        return
    if not re.fullmatch(r"[!-~]+", token):
        raise SystemExit("CURSEFORGE_API_TOKEN must contain one printable ASCII token.")
    if os.environ.get("GITHUB_RUN_ATTEMPT") != "1":
        print("CurseForge submission skipped on re-run. Check CurseForge before manually uploading.")
        return
    path = Path("releases") / f"GrosOrteil-{tag}.zip"
    with zipfile.ZipFile(path) as archive:
        toc = archive.read("GrosOrteil/GrosOrteil.toc").decode("utf-8-sig")
    ref = f"refs/tags/{tag}"
    tag_type = subprocess.check_output(["git", "cat-file", "-t", ref], text=True).strip()
    changelog = ""
    if tag_type == "tag":
        changelog = subprocess.check_output([
            "git", "for-each-ref", "--format=%(contents:subject)%0a%0a%(contents:body)", ref
        ], text=True).strip()
    try:
        version, metadata = build_metadata(tag, toc, changelog)
        metadata["gameVersions"] = [retail_version_id(version, token)]
        file_id = upload(path, metadata, token)
    except ValueError as exc:
        # Never pass a response, request header or token to Actions logs.
        raise SystemExit(f"{exc}. Check CurseForge before attempting a manual upload.") from None
    summary = f"CurseForge accepted file {file_id} for processing (project {PROJECT_ID})."
    print(summary)
    if os.environ.get("GITHUB_STEP_SUMMARY"):
        with Path(os.environ["GITHUB_STEP_SUMMARY"]).open("a", encoding="utf-8") as notes:
            notes.write(summary + "\n")


if __name__ == "__main__":
    main()
