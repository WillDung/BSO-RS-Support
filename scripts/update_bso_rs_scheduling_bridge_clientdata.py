"""Conditionally update the existing Bridge clientdata from a protected candidate."""

from __future__ import annotations

import argparse
import copy
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import urllib.error
import urllib.parse
import urllib.request
import uuid


FLOW_NAME = "ATSuggAvailabilityBridge"
TRIGGER_NAME = "manual"
TRIGGER_INPUT_KEY = "text"
TRIGGER_INPUT_TITLE = "requestJson"
GRAPH_REFERENCE = "shared_webcontents"
DATAVERSE_REFERENCE = "shared_commondataserviceforapps"
GRAPH_LOGICAL_NAME = "new_sharedwebcontents_8b646"
DATAVERSE_LOGICAL_NAME = "os_sr_avchk_dataverse_cr"
RUNTIME_GATE = "@and(outputs('Validate_request'), equals(false, true))"
REQUEST_KEYS = {
    "contractVersion",
    "requestId",
    "candidateId",
    "taId",
    "locationId",
    "interviewMode",
    "interviewDate",
    "startUtc",
    "endUtc",
}


class Stop(Exception):
    """A validation or remote operation stopped without retry."""


class NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, *args: object, **kwargs: object) -> None:
        return None


def require(condition: bool, code: str) -> None:
    if not condition:
        raise Stop(code)


def canonical(value: object) -> str:
    return json.dumps(value, ensure_ascii=False, sort_keys=True, separators=(",", ":"))


def load_json(path: Path) -> object:
    try:
        return json.loads(path.read_text(encoding="utf-8"))
    except (OSError, ValueError) as error:
        raise Stop(f"LOCAL_JSON_READ_FAILED:{path.name}") from error


def sha256_bytes(value: bytes) -> str:
    return hashlib.sha256(value).hexdigest()


def target_url(value: str) -> str:
    parsed = urllib.parse.urlsplit(value)
    require(
        parsed.scheme == "https"
        and re.fullmatch(r"[a-z0-9-]+\.crm[0-9]*\.dynamics\.com", parsed.netloc) is not None
        and parsed.path in ("", "/")
        and not parsed.query
        and not parsed.fragment,
        "INVALID_TARGET",
    )
    return f"https://{parsed.netloc}"


def cli_path(name: str) -> str | None:
    for candidate in (name, f"{name}.cmd", f"{name}.exe"):
        path = shutil.which(candidate)
        if path:
            return path
    return None


def command_prefix(executable: str, windows: bool | None = None) -> list[str]:
    if windows is None:
        windows = os.name == "nt"
    if windows and executable.lower().endswith((".cmd", ".bat")):
        return [os.environ.get("COMSPEC", "cmd.exe"), "/d", "/c", executable]
    return [executable]


def run_cli(executable: str, arguments: list[str]) -> subprocess.CompletedProcess[str]:
    return subprocess.run(
        [*command_prefix(executable), *arguments],
        capture_output=True,
        text=True,
        timeout=60,
        check=False,
    )


def workflow_id(value: object) -> str:
    try:
        return str(uuid.UUID(str(value)))
    except (ValueError, AttributeError, TypeError) as error:
        raise Stop("INVALID_FLOW_ID") from error


def clientdata_container(row: dict[str, object]) -> dict[str, object]:
    try:
        data = json.loads(str(row["clientdata"]))
    except (KeyError, ValueError, TypeError) as error:
        raise Stop("INVALID_FLOW_CLIENTDATA") from error
    require(isinstance(data, dict), "INVALID_FLOW_CLIENTDATA")
    return data


def walk_actions(value: object):
    if isinstance(value, dict):
        if value.get("type") == "Response":
            yield value
        for child in value.values():
            yield from walk_actions(child)
    elif isinstance(value, list):
        for child in value:
            yield from walk_actions(child)


def find_named_actions(actions: object, wanted: str):
    if not isinstance(actions, dict):
        return
    for name, action in actions.items():
        if name == wanted:
            yield action
        if not isinstance(action, dict):
            continue
        yield from find_named_actions(action.get("actions"), wanted)
        else_block = action.get("else")
        if isinstance(else_block, dict):
            yield from find_named_actions(else_block.get("actions"), wanted)


def assert_flow_identity(row: dict[str, object], flow: str) -> None:
    require(row.get("name") == FLOW_NAME, "WRONG_FLOW_NAME")
    require(workflow_id(row.get("workflowid")) == flow, "WRONG_FLOW_ID")
    require(row.get("statecode") == 1, "FLOW_NOT_IN_EXPECTED_ACTIVE_STATE")
    etag = row.get("@odata.etag")
    require(isinstance(etag, str) and re.fullmatch(r'W/"[0-9]+"', etag) is not None, "MISSING_ETAG")


def assert_flow_metadata_preserved(
    before: dict[str, object],
    after: dict[str, object],
) -> None:
    for field in ("workflowidunique", "_ownerid_value", "category", "type"):
        if field in before:
            require(
                field in after and canonical(after[field]) == canonical(before[field]),
                f"FLOW_{field.upper()}_CHANGED",
            )


def assert_expected_current(
    row: dict[str, object],
    flow: str,
    expected_etag: str,
    baseline_row: dict[str, object],
    baseline_container: dict[str, object],
) -> None:
    assert_flow_identity(row, flow)
    require(row.get("@odata.etag") == expected_etag, "ETAG_DRIFT_STOP")
    assert_flow_metadata_preserved(baseline_row, row)
    require(
        row.get("statuscode") == baseline_row.get("statuscode")
        and row.get("statecode") == baseline_row.get("statecode"),
        "FLOW_STATE_DRIFT_STOP",
    )
    require(
        canonical(clientdata_container(row)) == canonical(baseline_container),
        "FLOW_CLIENTDATA_DRIFT_STOP",
    )


def validate_candidate(
    candidate: dict[str, object],
    baseline: dict[str, object],
    source_definition: dict[str, object],
    disabled_schema_trial: bool = False,
) -> None:
    require(isinstance(candidate.get("properties"), dict), "CANDIDATE_PROPERTIES_MISSING")
    require(isinstance(baseline.get("properties"), dict), "BASELINE_PROPERTIES_MISSING")
    candidate_properties = candidate["properties"]
    baseline_properties = baseline["properties"]
    candidate_definition = candidate_properties.get("definition")
    baseline_definition = baseline_properties.get("definition")
    require(isinstance(candidate_definition, dict), "CANDIDATE_DEFINITION_MISSING")
    require(isinstance(baseline_definition, dict), "BASELINE_DEFINITION_MISSING")

    candidate_outer = copy.deepcopy(candidate)
    baseline_outer = copy.deepcopy(baseline)
    candidate_outer["properties"].pop("definition")
    baseline_outer["properties"].pop("definition")
    require(canonical(candidate_outer) == canonical(baseline_outer), "OUTER_CONTAINER_DRIFT")

    references = candidate_properties.get("connectionReferences")
    require(isinstance(references, dict), "CONNECTION_REFERENCES_MISSING")
    require(
        set(references) == {GRAPH_REFERENCE, DATAVERSE_REFERENCE},
        "UNEXPECTED_CONNECTION_REFERENCES",
    )
    graph_reference = references[GRAPH_REFERENCE]
    dataverse_reference = references[DATAVERSE_REFERENCE]
    require(
        graph_reference["api"]["name"] == GRAPH_REFERENCE
        and graph_reference["connection"]["connectionReferenceLogicalName"] == GRAPH_LOGICAL_NAME
        and graph_reference["runtimeSource"] == "embedded",
        "GRAPH_CONNECTION_CHANGED",
    )
    require(
        dataverse_reference["api"]["name"] == DATAVERSE_REFERENCE
        and dataverse_reference["connection"]["connectionReferenceLogicalName"]
        == DATAVERSE_LOGICAL_NAME
        and (
            dataverse_reference["runtimeSource"] == "invoker"
            if not disabled_schema_trial
            else dataverse_reference["runtimeSource"] == "embedded"
            and dataverse_reference.get("impersonation") == {"source": "invoker"}
        ),
        "DATAVERSE_CONNECTION_CHANGED",
    )

    parameters = candidate_definition.get("parameters", {})
    approved = parameters.get("approvedBsoUserIds", {}).get("defaultValue")
    baseline_approved = (
        baseline_definition.get("parameters", {})
        .get("approvedBsoUserIds", {})
        .get("defaultValue")
    )
    require(
        isinstance(approved, list)
        and len(approved) == 2
        and len({workflow_id(value) for value in approved}) == 2
        and all(value != str(uuid.UUID(int=0)) for value in approved),
        "APPROVED_ACTOR_ALLOWLIST_INVALID",
    )
    require(
        canonical(approved) == canonical(baseline_approved),
        "APPROVED_ACTOR_ALLOWLIST_CHANGED",
    )

    expected_definition = copy.deepcopy(source_definition)
    expected_definition["parameters"]["approvedBsoUserIds"]["defaultValue"] = approved
    require(
        canonical(candidate_definition) == canonical(expected_definition),
        "CANDIDATE_DIFFERS_FROM_REVIEWED_SOURCE",
    )

    triggers = candidate_definition.get("triggers")
    require(isinstance(triggers, dict) and set(triggers) == {TRIGGER_NAME}, "TRIGGER_CHANGED")
    trigger = triggers[TRIGGER_NAME]
    trigger_schema = trigger["inputs"]["schema"]
    trigger_properties = trigger_schema.get("properties", {})
    require(
        trigger.get("type") == "Request"
        and trigger.get("kind") == "PowerAppV2"
        and trigger_schema.get("type") == "object"
        and trigger_schema.get("required") == [TRIGGER_INPUT_KEY]
        and set(trigger_properties) == {TRIGGER_INPUT_KEY}
        and trigger_properties[TRIGGER_INPUT_KEY].get("type") == "string"
        and trigger_properties[TRIGGER_INPUT_KEY].get("title") == TRIGGER_INPUT_TITLE
        and "additionalProperties" not in trigger_schema,
        "OUTER_TRIGGER_SCHEMA_CHANGED",
    )

    root_actions = candidate_definition.get("actions")
    require(isinstance(root_actions, dict), "ACTIONS_MISSING")
    request_actions = root_actions["Try_request"]["actions"]
    require(
        request_actions["Parse_request_json_text"]["inputs"].get("content")
        == f"@triggerBody()?['{TRIGGER_INPUT_KEY}']",
        "TRIGGER_INPUT_BINDING_CHANGED",
    )
    inner_schema = request_actions["Parse_request_json_text"]["inputs"]["schema"]
    require(
        inner_schema.get("additionalProperties") is False
        and set(inner_schema.get("required", [])) == REQUEST_KEYS
        and set(inner_schema.get("properties", {})) == REQUEST_KEYS,
        "INNER_REQUEST_SCHEMA_CHANGED",
    )
    runtime_gate = request_actions["Runtime_enabled_gate"]
    require(runtime_gate.get("expression") == RUNTIME_GATE, "RUNTIME_GATE_NOT_HARD_FALSE")

    responses = list(walk_actions(root_actions))
    require(len(responses) == 1, "RESPONSE_COUNT_MISMATCH")
    response = responses[0]
    response_schema = response["inputs"]["schema"]
    require(
        response.get("kind") == "PowerApp"
        and response["inputs"].get("statusCode") == 200
        and set(response["inputs"].get("body", {})) == {"resulttext"}
        and response_schema.get("required") == ["resulttext"]
        and set(response_schema.get("properties", {})) == {"resulttext"}
        and response_schema["properties"]["resulttext"].get("type") == "string",
        "RESPONSE_CONTRACT_CHANGED",
    )

    original_graph = list(find_named_actions(baseline_definition.get("actions"), "Invoke_getSchedule"))
    candidate_graph = list(find_named_actions(root_actions, "Invoke_getSchedule"))
    require(len(original_graph) == 1 and len(candidate_graph) == 1, "GRAPH_ACTION_COUNT_MISMATCH")
    original_inputs = original_graph[0]["inputs"]
    candidate_inputs = candidate_graph[0]["inputs"]
    require(
        candidate_inputs["host"].get("operationId") == original_inputs["host"].get("operationId")
        and candidate_inputs["host"].get("apiId") == original_inputs["host"].get("apiId")
        and candidate_inputs["host"].get("connectionName") == GRAPH_REFERENCE
        and candidate_inputs["parameters"].get("request/method")
        == original_inputs["parameters"].get("request/method")
        == "POST"
        and candidate_inputs["parameters"].get("request/url")
        == original_inputs["parameters"].get("request/url")
        == "/v1.0/me/calendar/getSchedule",
        "GRAPH_GETSCHEDULE_OPERATION_CHANGED",
    )


def protected_backup_root() -> Path:
    local_app_data = os.environ.get("LOCALAPPDATA")
    require(bool(local_app_data), "LOCALAPPDATA_MISSING")
    root = Path(local_app_data, "ATSuggBridgeRewrite").resolve()
    require(
        not any((parent / ".git").exists() for parent in (root, *root.parents)),
        "BACKUP_INSIDE_GIT_WORKTREE",
    )
    root.mkdir(parents=True, exist_ok=True)
    return root


def assert_outside_git(path: Path) -> None:
    resolved = path.resolve()
    require(
        not any((parent / ".git").exists() for parent in (resolved, *resolved.parents)),
        "TARGET_BOUND_FILE_INSIDE_GIT_WORKTREE",
    )


def save_new(path: Path, value: object) -> None:
    try:
        with path.open("x", encoding="utf-8") as output:
            json.dump(value, output, ensure_ascii=False, indent=2)
    except OSError as error:
        raise Stop(f"PRIVATE_BACKUP_FAILED:{path.name}") from error


class API:
    def __init__(self, target: str) -> None:
        self.target = target
        self.opener = urllib.request.build_opener(NoRedirect())
        pac = cli_path("pac")
        require(bool(pac), "PAC_CLI_MISSING")
        try:
            pac_result = run_cli(pac, ["org", "who"])
        except (OSError, subprocess.TimeoutExpired) as error:
            raise Stop("PAC_WHO_UNAVAILABLE") from error
        require(pac_result.returncode == 0, "PAC_WHO_FAILED")

        def pac_field(output: str, name: str) -> str:
            match = re.search(
                rf"^\s*{re.escape(name)}:\s*(.*?)\s*$",
                output,
                re.MULTILINE,
            )
            require(match is not None and bool(match.group(1)), "PAC_IDENTITY_INCOMPLETE")
            return match.group(1).strip()

        pac_target = target_url(pac_field(pac_result.stdout, "Org URL"))
        self.pac_user = workflow_id(pac_field(pac_result.stdout, "User ID"))
        self.pac_organization = workflow_id(pac_field(pac_result.stdout, "Org ID"))
        pac_email = pac_field(pac_result.stdout, "User Email")
        pac_environment = workflow_id(pac_field(pac_result.stdout, "Environment ID"))
        require(pac_target == target, "PAC_TARGET_MISMATCH")
        try:
            auth_result = run_cli(pac, ["auth", "who"])
        except (OSError, subprocess.TimeoutExpired) as error:
            raise Stop("PAC_AUTH_WHO_UNAVAILABLE") from error
        require(auth_result.returncode == 0, "PAC_AUTH_WHO_FAILED")
        pac_tenant = workflow_id(pac_field(auth_result.stdout, "Tenant Id"))
        require(
            workflow_id(pac_field(auth_result.stdout, "Organization Id")) == self.pac_organization
            and workflow_id(pac_field(auth_result.stdout, "Environment Id")) == pac_environment
            and pac_field(auth_result.stdout, "User").casefold() == pac_email.casefold(),
            "PAC_AUTH_IDENTITY_MISMATCH",
        )

        az = cli_path("az")
        require(bool(az), "AZ_CLI_MISSING")
        try:
            accounts_result = run_cli(az, ["account", "show", "--output", "json"])
        except (OSError, subprocess.TimeoutExpired) as error:
            raise Stop("EXISTING_AZ_AUTH_UNAVAILABLE") from error
        require(accounts_result.returncode == 0, "EXISTING_AZ_AUTH_FAILED")
        try:
            account = json.loads(accounts_result.stdout)
        except ValueError as error:
            raise Stop("EXISTING_AZ_AUTH_FAILED") from error
        require(isinstance(account, dict), "ACTIVE_AZ_ACCOUNT_MISSING")
        require(
            account.get("isDefault") is True
            and account.get("state") == "Enabled"
            and isinstance(account.get("user"), dict)
            and account["user"].get("type") == "user"
            and str(account["user"].get("name", "")).casefold() == pac_email.casefold()
            and bool(account.get("id"))
            and bool(account.get("tenantId")),
            "ACTIVE_AZ_ACCOUNT_MISMATCH",
        )
        subscription = workflow_id(account["id"])
        require(workflow_id(account["tenantId"]) == pac_tenant, "AZ_TENANT_MISMATCH")
        try:
            token_result = run_cli(
                az,
                [
                    "account",
                    "get-access-token",
                    "--subscription",
                    subscription,
                    "--resource",
                    target,
                    "--output",
                    "json",
                ],
            )
        except (OSError, subprocess.TimeoutExpired) as error:
            raise Stop("EXISTING_AZ_AUTH_UNAVAILABLE") from error
        require(token_result.returncode == 0, "EXISTING_AZ_AUTH_FAILED")
        try:
            self.token = json.loads(token_result.stdout)["accessToken"]
        except (KeyError, ValueError, TypeError) as error:
            raise Stop("EXISTING_AZ_AUTH_FAILED") from error
        who = self.call("GET", "WhoAmI")[1]
        require(
            isinstance(who, dict)
            and bool(who.get("UserId"))
            and bool(who.get("OrganizationId")),
            "WHOAMI_FAILED",
        )
        require(
            workflow_id(who["UserId"]) == self.pac_user
            and workflow_id(who["OrganizationId"]) == self.pac_organization,
            "WHOAMI_IDENTITY_MISMATCH",
        )
        self.organization = self.pac_organization

    def call(
        self,
        method: str,
        path: str,
        body: dict[str, object] | None = None,
        etag: str | None = None,
    ) -> tuple[int, object | None]:
        headers = {
            "Authorization": f"Bearer {self.token}",
            "Accept": "application/json",
            "OData-Version": "4.0",
            "OData-MaxVersion": "4.0",
        }
        data = None
        if body is not None:
            headers["Content-Type"] = "application/json; charset=utf-8"
            data = json.dumps(body, separators=(",", ":"), ensure_ascii=False).encode("utf-8")
        if etag is not None:
            headers["If-Match"] = etag
        request = urllib.request.Request(
            f"{self.target}/api/data/v9.2/{path}",
            headers=headers,
            method=method,
            data=data,
        )
        try:
            with self.opener.open(request, timeout=60) as response:
                payload = response.read(16 * 1024 * 1024 + 1)
                require(len(payload) <= 16 * 1024 * 1024, "RESPONSE_TOO_LARGE")
                return response.status, json.loads(payload) if payload else None
        except urllib.error.HTTPError as error:
            raise Stop(f"{method}_HTTP_{error.code}_NO_RETRY") from None
        except (OSError, ValueError) as error:
            raise Stop(f"{method}_RESULT_UNCERTAIN_NO_RETRY") from error

    def read(self, flow: str) -> dict[str, object]:
        result = self.call("GET", f"workflows({flow})")[1]
        require(isinstance(result, dict), "FLOW_READ_FAILED")
        return result

    def patch_clientdata(self, flow: str, clientdata: str, etag: str) -> int:
        return self.call(
            "PATCH",
            f"workflows({flow})",
            {"clientdata": clientdata},
            etag,
        )[0]

    def require_write_access(self, flow: str) -> None:
        target = urllib.parse.quote(
            json.dumps({"@odata.id": f"workflows({flow})"}, separators=(",", ":")),
            safe="",
        )
        result = self.call(
            "GET",
            f"systemusers({self.pac_user})/Microsoft.Dynamics.CRM."
            f"RetrievePrincipalAccess(Target=@target)?@target={target}",
        )[1]
        rights = result.get("AccessRights") if isinstance(result, dict) else None
        require(
            isinstance(rights, str) and "WriteAccess" in {r.strip() for r in rights.split(",")},
            "FLOW_WRITE_ACCESS_MISSING",
        )


def read_protected_baseline(directory: Path, target: str):
    before = load_json(directory / "before.json")
    baseline = load_json(directory / "candidate.json")
    after = load_json(directory / "after.json")
    require(isinstance(before, dict) and isinstance(baseline, dict) and isinstance(after, dict),
            "PROTECTED_BASELINE_INVALID")
    require(target_url(str(before.get("target", ""))) == target, "PROTECTED_TARGET_MISMATCH")
    row = before.get("row")
    require(isinstance(row, dict), "PROTECTED_BASELINE_ROW_MISSING")
    flow = workflow_id(before.get("flow"))
    require(workflow_id(row.get("workflowid")) == flow, "PROTECTED_FLOW_ID_MISMATCH")
    require(row.get("name") == FLOW_NAME and row.get("statecode") == 1, "PROTECTED_FLOW_MISMATCH")
    etag = after.get("etag")
    require(isinstance(etag, str) and re.fullmatch(r'W/"[0-9]+"', etag) is not None,
            "PROTECTED_ETAG_MISSING")
    return before, row, baseline, etag, flow


def check_target_identity(api: API, before: dict[str, object]) -> None:
    require(
        workflow_id(api.organization) == workflow_id(before.get("organization")),
        "TARGET_ORGANIZATION_MISMATCH",
    )
    row = before.get("row")
    require(
        isinstance(row, dict)
        and workflow_id(row.get("_ownerid_value")) == api.pac_user,
        "TARGET_OWNER_MISMATCH",
    )


def disabled_trial_candidate(
    protected: dict[str, object],
    current: dict[str, object],
    source_definition: dict[str, object],
) -> dict[str, object]:
    expected_current = copy.deepcopy(protected)
    reference = expected_current["properties"]["connectionReferences"][DATAVERSE_REFERENCE]
    require(
        reference.get("runtimeSource") == "invoker" and "impersonation" not in reference,
        "PROTECTED_DATAVERSE_REFERENCE_NOT_V2",
    )
    reference["runtimeSource"] = "embedded"
    reference["impersonation"] = {"source": "invoker"}
    require(canonical(current) == canonical(expected_current), "UNAPPROVED_CONTAINER_DRIFT")

    candidate = copy.deepcopy(current)
    definition = candidate["properties"]["definition"]
    triggers = definition["triggers"]
    old_name = "When_Power_App_calls_bridge"
    require(set(triggers) == {old_name}, "PROTECTED_TRIGGER_NOT_V2")
    trigger = triggers.pop(old_name)
    schema = trigger["inputs"]["schema"]
    require(
        schema.get("required") == ["requestJson"]
        and set(schema.get("properties", {})) == {"requestJson"}
        and schema["properties"]["requestJson"].get("title") == "requestJson",
        "PROTECTED_TRIGGER_SCHEMA_NOT_V2",
    )
    schema["required"] = ["text"]
    schema["properties"]["text"] = schema["properties"].pop("requestJson")
    triggers["manual"] = trigger
    parser = definition["actions"]["Try_request"]["actions"]["Parse_request_json_text"]["inputs"]
    require(parser.get("content") == "@triggerBody()?['requestJson']", "PROTECTED_PARSER_NOT_V2")
    parser["content"] = "@triggerBody()?['text']"
    validate_candidate(candidate, current, source_definition, disabled_schema_trial=True)
    return candidate


def verify_v2_candidate_receipt(
    baseline_dir: Path, candidate_path: Path, protected: dict[str, object]
) -> None:
    assert_outside_git(candidate_path)
    receipt = load_json(baseline_dir / "candidate.receipt.json")
    candidate_bytes = candidate_path.read_bytes()
    require(
        isinstance(receipt, dict)
        and receipt.get("candidateSha256") == sha256_bytes(candidate_bytes)
        and receipt.get("runtimeEnabled") is False
        and canonical(json.loads(candidate_bytes)) == canonical(protected),
        "PROTECTED_V2_RECEIPT_MISMATCH",
    )


def run_disabled_schema_trial(args: argparse.Namespace) -> None:
    target = target_url(args.target)
    baseline_dir = args.baseline_dir.resolve()
    assert_outside_git(baseline_dir)
    before, baseline_row, protected, _, flow = read_protected_baseline(baseline_dir, target)
    verify_v2_candidate_receipt(baseline_dir, args.protected_v2_candidate.resolve(), protected)
    after = load_json(baseline_dir / "after.json")
    require(after.get("status") == "SAVED_AND_VERIFIED", "PROTECTED_V2_NOT_VERIFIED")
    source_path = Path(__file__).resolve().parents[1] / "automation/SchedulingAvailabilityBridge/definition.json"
    source_definition = load_json(source_path)
    require(isinstance(source_definition, dict), "SOURCE_DEFINITION_INVALID")

    api = API(target)
    check_target_identity(api, before)
    current = api.read(flow)
    assert_flow_identity(current, flow)
    assert_flow_metadata_preserved(baseline_row, current)
    require(
        current.get("statecode") == baseline_row.get("statecode")
        and current.get("statuscode") == baseline_row.get("statuscode"),
        "FLOW_STATE_DRIFT_STOP",
    )
    current_container = clientdata_container(current)
    candidate = disabled_trial_candidate(protected, current_container, source_definition)
    api.require_write_access(flow)
    if not args.apply:
        print("READY: disabled schema trial verified; no tenant write.")
        return

    backup_dir = protected_backup_root() / f"apply-{uuid.uuid4().hex}"
    backup_dir.mkdir()
    save_new(
        backup_dir / "before.json",
        {
            "target": target,
            "organization": api.organization,
            "flow": flow,
            "row": current,
            "expectedEtag": current["@odata.etag"],
            "mode": "disabled-schema-trial",
        },
    )
    save_new(backup_dir / "candidate.json", candidate)
    print(f"PRIVATE_RECOVERY_FOLDER: {backup_dir}", flush=True)

    latest = api.read(flow)
    require(canonical(latest) == canonical(current), "PRETRIAL_ROW_DRIFT_STOP")
    api.require_write_access(flow)
    status = api.patch_clientdata(
        flow,
        json.dumps(candidate, ensure_ascii=False, separators=(",", ":")),
        current["@odata.etag"],
    )
    require(status == 204, "EXPECTED_HTTP_204_NO_RETRY")
    print("PATCH_ACCEPTED: HTTP 204", flush=True)
    saved = api.read(flow)
    assert_flow_identity(saved, flow)
    require(canonical(clientdata_container(saved)) == canonical(candidate), "READBACK_MISMATCH_STOP_NO_AUTOMATIC_RETRY")
    ignored = {"@odata.etag", "versionnumber", "modifiedon", "clientdata"}
    require(
        canonical({k: v for k, v in saved.items() if k not in ignored})
        == canonical({k: v for k, v in current.items() if k not in ignored}),
        "READBACK_ROW_METADATA_MISMATCH",
    )
    save_new(backup_dir / "after.json", {"etag": saved["@odata.etag"], "status": "SAVED_AND_VERIFIED"})
    print("SAVED_AND_VERIFIED: disabled schema trial; Studio binding not yet verified.")


def run_update(args: argparse.Namespace) -> None:
    target = target_url(args.target)
    baseline_dir = args.baseline_dir.resolve()
    assert_outside_git(baseline_dir)
    before, baseline_row, baseline, expected_etag, flow = read_protected_baseline(
        baseline_dir, target
    )
    candidate_path = args.candidate_path.resolve()
    receipt_path = Path(args.receipt_path).resolve() if args.receipt_path else Path(
        f"{candidate_path}.receipt.json"
    )
    assert_outside_git(candidate_path)
    assert_outside_git(receipt_path)
    candidate_bytes = candidate_path.read_bytes()
    candidate = json.loads(candidate_bytes)
    receipt = load_json(receipt_path)
    source_path = Path(__file__).resolve().parents[1] / (
        "automation/SchedulingAvailabilityBridge/definition.json"
    )
    source_bytes = source_path.read_bytes()
    source_definition = json.loads(source_bytes)
    require(isinstance(candidate, dict) and isinstance(receipt, dict), "CANDIDATE_INVALID")
    require(
        receipt.get("candidateSha256") == sha256_bytes(candidate_bytes)
        and receipt.get("sourceDefinitionSha256") == sha256_bytes(source_bytes)
        and receipt.get("recoveredBridgeSha256")
        == sha256_bytes((baseline_dir / "candidate.json").read_bytes()),
        "CANDIDATE_RECEIPT_HASH_MISMATCH",
    )
    require(
        receipt.get("status") == "LOCAL_TARGET_BOUND_CANDIDATE_NOT_DEPLOYED"
        and receipt.get("runtimeEnabled") is False
        and receipt.get("bindingRuntimeVerified") is False
        and receipt.get("newConnections") == 0
        and receipt.get("tenantWrites") == 0
        and receipt.get("manualActionDiscovered") is False,
        "CANDIDATE_RECEIPT_NOT_SAFE",
    )
    validate_candidate(candidate, baseline, source_definition)

    api = API(target)
    check_target_identity(api, before)
    current = api.read(flow)
    assert_expected_current(current, flow, expected_etag, baseline_row, baseline)
    if not args.apply:
        print("READY: exact protected WADL-v1 baseline and candidate verified; no tenant write.")
        return

    backup_root = protected_backup_root()
    backup_dir = backup_root / f"apply-{uuid.uuid4().hex}"
    backup_dir.mkdir()
    save_new(
        backup_dir / "before.json",
        {
            "target": target,
            "organization": api.organization,
            "flow": flow,
            "row": current,
            "expectedEtag": expected_etag,
        },
    )
    save_new(backup_dir / "candidate.json", candidate)
    save_new(backup_dir / "candidate.receipt.json", receipt)
    print(f"PRIVATE_RECOVERY_FOLDER: {backup_dir}", flush=True)

    latest = api.read(flow)
    assert_expected_current(latest, flow, expected_etag, baseline_row, baseline)
    api.require_write_access(flow)
    serialized_candidate = json.dumps(candidate, ensure_ascii=False, separators=(",", ":"))
    status = api.patch_clientdata(flow, serialized_candidate, latest["@odata.etag"])
    require(status == 204, "EXPECTED_HTTP_204_NO_RETRY")
    print(f"PATCH_ACCEPTED: HTTP {status}", flush=True)
    saved = api.read(flow)
    assert_flow_identity(saved, flow)
    require(
        saved.get("statecode") == current.get("statecode")
        and saved.get("statuscode") == current.get("statuscode")
        and canonical(clientdata_container(saved)) == canonical(candidate),
        "READBACK_MISMATCH_STOP_NO_AUTOMATIC_RETRY",
    )
    assert_flow_metadata_preserved(current, saved)
    save_new(
        backup_dir / "after.json",
        {"etag": saved["@odata.etag"], "status": "SAVED_AND_VERIFIED"},
    )
    print("SAVED_AND_VERIFIED: candidate saved; runtime remains disabled; no binding or runtime claim.")


def run_rollback(args: argparse.Namespace) -> None:
    target = target_url(args.target)
    backup_dir = args.rollback_dir.resolve()
    before = load_json(backup_dir / "before.json")
    candidate = load_json(backup_dir / "candidate.json")
    after = load_json(backup_dir / "after.json")
    require(
        isinstance(before, dict) and isinstance(candidate, dict) and isinstance(after, dict),
        "ROLLBACK_RECEIPT_INVALID",
    )
    require(target_url(str(before.get("target", ""))) == target, "ROLLBACK_TARGET_MISMATCH")
    flow = workflow_id(before.get("flow"))
    original_row = before.get("row")
    require(isinstance(original_row, dict), "ROLLBACK_ORIGINAL_ROW_MISSING")
    api = API(target)
    check_target_identity(api, before)
    current = api.read(flow)
    assert_flow_identity(current, flow)
    require(current.get("@odata.etag") == after.get("etag"), "ROLLBACK_ETAG_CONFLICT")
    require(
        canonical(clientdata_container(current)) == canonical(candidate)
        and current.get("statecode") == original_row.get("statecode")
        and current.get("statuscode") == original_row.get("statuscode"),
        "ROLLBACK_CURRENT_VALUE_CONFLICT",
    )
    assert_flow_metadata_preserved(original_row, current)
    api.require_write_access(flow)
    status = api.patch_clientdata(flow, str(original_row["clientdata"]), current["@odata.etag"])
    require(status in (200, 204), "ROLLBACK_PATCH_UNCERTAIN_NO_RETRY")
    restored = api.read(flow)
    assert_flow_identity(restored, flow)
    assert_flow_metadata_preserved(original_row, restored)
    require(
        canonical(clientdata_container(restored))
        == canonical(json.loads(str(original_row["clientdata"])))
        and restored.get("statecode") == original_row.get("statecode")
        and restored.get("statuscode") == original_row.get("statuscode"),
        "ROLLBACK_READBACK_MISMATCH",
    )
    save_new(
        backup_dir / "rollback.json",
        {"etag": restored["@odata.etag"], "status": "ROLLBACK_VERIFIED"},
    )
    print("ROLLBACK_VERIFIED: immediate pre-update clientdata restored; no automatic retry.")


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--target", required=True)
    parser.add_argument("--baseline-dir", type=Path)
    parser.add_argument("--candidate-path", type=Path)
    parser.add_argument("--receipt-path", type=Path)
    parser.add_argument("--disabled-schema-trial", action="store_true")
    parser.add_argument("--protected-v2-candidate", type=Path)
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--apply", action="store_true")
    mode.add_argument("--rollback-dir", type=Path)
    args = parser.parse_args()
    try:
        if args.rollback_dir:
            run_rollback(args)
        elif args.disabled_schema_trial:
            require(args.baseline_dir is not None, "BASELINE_DIRECTORY_REQUIRED")
            require(args.protected_v2_candidate is not None, "PROTECTED_V2_CANDIDATE_REQUIRED")
            require(args.candidate_path is None and args.receipt_path is None, "UNEXPECTED_CANDIDATE_ARGUMENT")
            run_disabled_schema_trial(args)
        else:
            require(args.protected_v2_candidate is None, "UNEXPECTED_V2_CANDIDATE_ARGUMENT")
            require(args.baseline_dir is not None, "BASELINE_DIRECTORY_REQUIRED")
            require(args.candidate_path is not None, "CANDIDATE_PATH_REQUIRED")
            run_update(args)
    except Stop as error:
        print(f"STOP: {error}", file=sys.stderr)
        return 1
    except (KeyError, TypeError, ValueError, OSError, subprocess.TimeoutExpired) as error:
        print(f"STOP: local or service response error ({type(error).__name__}); no automatic retry.",
              file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
