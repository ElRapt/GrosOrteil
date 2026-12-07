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
    return {
        "displayName": f"GrosOrteil {tag}",
        "gameVersionNames": [f"{major}.{minor}.{patch}"],
        "releaseType": "release",
        "changelogType": "markdown",
        "changelog": changelog.strip() or f"GrosOrteil {tag}.",
    }


def upload(zip_path, metadata, token):
    # A single POST to a fixed host: no redirect, automatic retry or exposed response body.
    boundary = uuid.uuid4().hex
    data = (
        f'--{boundary}\r\nContent-Disposition: form-data; name="metadata"\r\n'
        'Content-Type: application/json\r\n\r\n'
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
        if response.status not in (200, 201):
            raise ValueError(f"CurseForge responded with HTTP {response.status}")
        raw = response.read(64 * 1024)
        try:
            file_id = json.loads(raw)["id"]
        except (ValueError, KeyError, TypeError):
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
    metadata = build_metadata(tag, toc, changelog)
    try:
        file_id = upload(path, metadata, token)
    except ValueError as exc:
        # Never pass a response, request header or token to Actions logs.
        raise SystemExit(f"{exc}. Check CurseForge before attempting a manual upload.") from None
    print(f"CurseForge accepted file {file_id} for processing (project {PROJECT_ID}).")


if __name__ == "__main__":
    main()
