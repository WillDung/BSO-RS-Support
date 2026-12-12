import copy
import json
from pathlib import Path
import sys
import tempfile
from types import SimpleNamespace
import unittest
from unittest import mock
import uuid


ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "scripts"))

import update_bso_rs_scheduling_bridge_clientdata as updater


class CandidateValidationTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        source_path = ROOT / "automation" / "SchedulingAvailabilityBridge" / "definition.json"
        cls.source = json.loads(source_path.read_text(encoding="utf-8"))

    def make_candidate(self, source=None):
        source_definition = copy.deepcopy(source or self.source)
        actor_ids = [
            "136d8045-cb4c-4a78-8e05-ef85c7a6e213",
            "1e080ca7-1108-4c7e-b25d-11e46674cc5b",
        ]
        source_definition["parameters"]["approvedBsoUserIds"]["defaultValue"] = actor_ids
        references = {
            updater.GRAPH_REFERENCE: {
                "api": {"name": updater.GRAPH_REFERENCE},
                "connection": {
                    "connectionReferenceLogicalName": updater.GRAPH_LOGICAL_NAME
                },
                "runtimeSource": "embedded",
            },
            updater.DATAVERSE_REFERENCE: {
                "api": {"name": updater.DATAVERSE_REFERENCE},
                "connection": {
                    "connectionReferenceLogicalName": updater.DATAVERSE_LOGICAL_NAME
                },
                "runtimeSource": "invoker",
            },
        }
        source_actions = updater.find_named_actions(
            source_definition["actions"], "Invoke_getSchedule"
        )
        graph_action = copy.deepcopy(next(source_actions))
        baseline = {
            "schemaVersion": "1.0.0.0",
            "properties": {
                "preservedMetadata": "synthetic",
                "connectionReferences": copy.deepcopy(references),
                "definition": {
                    "parameters": {
                        "approvedBsoUserIds": {"defaultValue": actor_ids}
                    },
                    "actions": {"Invoke_getSchedule": graph_action},
                },
            },
        }
        candidate = {
            "schemaVersion": "1.0.0.0",
            "properties": {
                "preservedMetadata": "synthetic",
                "connectionReferences": references,
                "definition": copy.deepcopy(source_definition),
            },
        }
        return candidate, baseline, source_definition

    def test_accepts_reviewed_source_with_existing_connections_and_disabled_runtime(self):
        candidate, baseline, source_definition = self.make_candidate()

        updater.validate_candidate(candidate, baseline, source_definition)

    def test_rejects_connection_reference_changes(self):
        candidate, baseline, source_definition = self.make_candidate()
        candidate["properties"]["connectionReferences"][updater.GRAPH_REFERENCE][
            "runtimeSource"
        ] = "invoker"

        with self.assertRaises(updater.Stop):
            updater.validate_candidate(candidate, baseline, source_definition)

    def test_rejects_runtime_gate_changes_even_if_candidate_matches_source(self):
        altered_source = copy.deepcopy(self.source)
        altered_source["actions"]["Try_request"]["actions"]["Runtime_enabled_gate"][
            "expression"
        ] = "@equals(true, true)"
        candidate, baseline, source_definition = self.make_candidate(altered_source)

        with self.assertRaises(updater.Stop):
            updater.validate_candidate(candidate, baseline, source_definition)

    def test_rejects_additional_responses(self):
        altered_source = copy.deepcopy(self.source)
        original_response = next(updater.walk_actions(altered_source["actions"]))
        altered_source["actions"]["Second_response"] = copy.deepcopy(original_response)
        candidate, baseline, source_definition = self.make_candidate(altered_source)

        with self.assertRaises(updater.Stop):
            updater.validate_candidate(candidate, baseline, source_definition)

    def test_rejects_unreviewed_definition_drift(self):
        candidate, baseline, source_definition = self.make_candidate()
        candidate["properties"]["definition"]["outputs"]["unexpected"] = True

        with self.assertRaises(updater.Stop):
            updater.validate_candidate(candidate, baseline, source_definition)


class UpdateResponseTests(unittest.TestCase):
    def test_apply_rejects_non_204_without_retry_or_success_receipt(self):
        class FakeAPI:
            organization = "544ab14a-e430-482a-80dd-242a239ead35"

            def __init__(self):
                self.read_count = 0
                self.patch_count = 0

            def read(self, flow):
                self.read_count += 1
                return {"@odata.etag": 'W/"7"'}

            def patch_clientdata(self, flow, clientdata, etag):
                self.patch_count += 1
                return 200

            def require_write_access(self, flow):
                pass

        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            baseline_dir = root / "baseline"
            baseline_dir.mkdir()
            candidate_path = root / "candidate.json"
            receipt_path = root / "candidate.receipt.json"
            backup_root = root / "private-backups"
            backup_root.mkdir()

            candidate_bytes = json.dumps(
                {"properties": {}},
                separators=(",", ":"),
            ).encode("utf-8")
            recovered_bytes = b'{"version":"synthetic-baseline"}'
            candidate_path.write_bytes(candidate_bytes)
            (baseline_dir / "candidate.json").write_bytes(recovered_bytes)
            source_path = (
                ROOT / "automation" / "SchedulingAvailabilityBridge" / "definition.json"
            )
            source_bytes = source_path.read_bytes()
            receipt = {
                "candidateSha256": updater.sha256_bytes(candidate_bytes),
                "sourceDefinitionSha256": updater.sha256_bytes(source_bytes),
                "recoveredBridgeSha256": updater.sha256_bytes(recovered_bytes),
                "status": "LOCAL_TARGET_BOUND_CANDIDATE_NOT_DEPLOYED",
                "runtimeEnabled": False,
                "bindingRuntimeVerified": False,
                "newConnections": 0,
                "tenantWrites": 0,
                "manualActionDiscovered": False,
            }
            receipt_path.write_text(json.dumps(receipt), encoding="utf-8")

            before = {"organization": "544ab14a-e430-482a-80dd-242a239ead35"}
            baseline = {"properties": {}}
            baseline_row = {}
            expected_etag = 'W/"7"'
            flow = "d17241d0-c4f1-4f4a-9c89-8161b13cbebf"
            api = FakeAPI()
            args = SimpleNamespace(
                target="https://synthetic.crm4.dynamics.com",
                baseline_dir=baseline_dir,
                candidate_path=candidate_path,
                receipt_path=receipt_path,
                apply=True,
            )

            with (
                mock.patch.object(updater, "assert_outside_git"),
                mock.patch.object(
                    updater,
                    "read_protected_baseline",
                    return_value=(before, baseline_row, baseline, expected_etag, flow),
                ),
                mock.patch.object(updater, "validate_candidate"),
                mock.patch.object(updater, "API", return_value=api),
                mock.patch.object(updater, "check_target_identity"),
                mock.patch.object(updater, "assert_expected_current"),
                mock.patch.object(updater, "protected_backup_root", return_value=backup_root),
            ):
                with self.assertRaisesRegex(updater.Stop, "EXPECTED_HTTP_204_NO_RETRY"):
                    updater.run_update(args)

            self.assertEqual(api.read_count, 2)
            self.assertEqual(api.patch_count, 1)
            recovery_dirs = list(backup_root.iterdir())
            self.assertEqual(len(recovery_dirs), 1)
            self.assertFalse((recovery_dirs[0] / "after.json").exists())


class DisabledSchemaTrialTests(unittest.TestCase):
    def setUp(self):
        helper = CandidateValidationTests()
        helper.source = json.loads(
            (ROOT / "automation" / "SchedulingAvailabilityBridge" / "definition.json").read_text(
                encoding="utf-8"
            )
        )
        candidate, _, self.source = helper.make_candidate()
        self.protected = copy.deepcopy(candidate)
        properties = self.protected["properties"]
        properties["connectionReferences"][updater.DATAVERSE_REFERENCE]["runtimeSource"] = "invoker"
        definition = properties["definition"]
        trigger = definition["triggers"].pop("manual")
        schema = trigger["inputs"]["schema"]
        schema["required"] = ["requestJson"]
        schema["properties"]["requestJson"] = schema["properties"].pop("text")
        definition["triggers"]["When_Power_App_calls_bridge"] = trigger
        definition["actions"]["Try_request"]["actions"]["Parse_request_json_text"]["inputs"][
            "content"
        ] = "@triggerBody()?['requestJson']"
        self.current = copy.deepcopy(self.protected)
        reference = self.current["properties"]["connectionReferences"][updater.DATAVERSE_REFERENCE]
        reference["runtimeSource"] = "embedded"
        reference["impersonation"] = {"source": "invoker"}

    def test_builds_only_native_trigger_changes_preserving_current_references(self):
        candidate = updater.disabled_trial_candidate(self.protected, self.current, self.source)
        self.assertEqual(
            candidate["properties"]["connectionReferences"],
            self.current["properties"]["connectionReferences"],
        )
        self.assertEqual(
            candidate["properties"]["definition"]["actions"]["Try_request"]["actions"][
                "Runtime_enabled_gate"
            ]["expression"],
            updater.RUNTIME_GATE,
        )
        self.assertIn("manual", candidate["properties"]["definition"]["triggers"])

    def test_rejects_unapproved_current_drift(self):
        for change in ("reference", "impersonation", "actor", "definition", "gate"):
            with self.subTest(change=change):
                current = copy.deepcopy(self.current)
                props = current["properties"]
                if change == "reference":
                    props["connectionReferences"][updater.GRAPH_REFERENCE]["runtimeSource"] = "invoker"
                elif change == "impersonation":
                    props["connectionReferences"][updater.DATAVERSE_REFERENCE]["impersonation"]["extra"] = True
                elif change == "actor":
                    props["definition"]["parameters"]["approvedBsoUserIds"]["defaultValue"].reverse()
                elif change == "definition":
                    props["definition"]["outputs"]["unexpected"] = True
                else:
                    props["definition"]["actions"]["Try_request"]["actions"]["Runtime_enabled_gate"][
                        "expression"
                    ] = "@equals(true, true)"
                with self.assertRaises(updater.Stop):
                    updater.disabled_trial_candidate(self.protected, current, self.source)

    def test_rejects_unreviewed_source_and_disabled_gate_changes(self):
        source = copy.deepcopy(self.source)
        source["outputs"]["unexpected"] = True
        with self.assertRaises(updater.Stop):
            updater.disabled_trial_candidate(self.protected, self.current, source)
        protected = copy.deepcopy(self.protected)
        current = copy.deepcopy(self.current)
        for container in (protected, current):
            container["properties"]["definition"]["actions"]["Try_request"]["actions"][
                "Runtime_enabled_gate"
            ]["expression"] = "@equals(true, true)"
        source = copy.deepcopy(self.source)
        source["actions"]["Try_request"]["actions"]["Runtime_enabled_gate"][
            "expression"
        ] = "@equals(true, true)"
        with self.assertRaises(updater.Stop):
            updater.disabled_trial_candidate(protected, current, source)

    def test_requires_matching_v2_receipt_and_semantic_baseline(self):
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            path = root / "original.json"
            original = json.dumps(self.protected).encode("utf-8")
            path.write_bytes(original)
            (root / "candidate.receipt.json").write_text(
                json.dumps({"candidateSha256": updater.sha256_bytes(original), "runtimeEnabled": False}),
                encoding="utf-8",
            )
            with mock.patch.object(updater, "assert_outside_git"):
                updater.verify_v2_candidate_receipt(root, path, self.protected)
                path.write_bytes(original + b" ")
                with self.assertRaisesRegex(updater.Stop, "PROTECTED_V2_RECEIPT_MISMATCH"):
                    updater.verify_v2_candidate_receipt(root, path, self.protected)

    def test_stale_pretrial_row_never_patches(self):
        class FakeAPI:
            organization = IdentityTests.organization
            pac_user = IdentityTests.user

            def __init__(self, row):
                self.row = row
                self.read_count = 0
                self.patch_count = 0

            def read(self, flow):
                self.read_count += 1
                row = dict(self.row)
                if self.read_count > 1:
                    row["@odata.etag"] = 'W/"9"'
                return row

            def require_write_access(self, flow):
                pass

            def patch_clientdata(self, flow, clientdata, etag):
                self.patch_count += 1
                return 204

        flow = IdentityTests.flow
        row = {
            "workflowid": flow,
            "name": updater.FLOW_NAME,
            "_ownerid_value": IdentityTests.user,
            "statecode": 1,
            "statuscode": 2,
            "@odata.etag": 'W/"8"',
            "clientdata": json.dumps(self.current),
        }
        before = {"organization": IdentityTests.organization, "row": row}
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            (root / "after.json").write_text('{"status":"SAVED_AND_VERIFIED"}', encoding="utf-8")
            api = FakeAPI(row)
            args = SimpleNamespace(
                target=IdentityTests.target, baseline_dir=root, protected_v2_candidate=root / "candidate.json", apply=True
            )
            with (
                mock.patch.object(updater, "assert_outside_git"),
                mock.patch.object(updater, "read_protected_baseline", return_value=(before, row, self.protected, 'W/"1"', flow)),
                mock.patch.object(updater, "verify_v2_candidate_receipt"),
                mock.patch.object(updater, "API", return_value=api),
                mock.patch.object(updater, "protected_backup_root", return_value=root),
            ):
                with self.assertRaisesRegex(updater.Stop, "PRETRIAL_ROW_DRIFT_STOP"):
                    updater.run_disabled_schema_trial(args)
            self.assertEqual(api.patch_count, 0)

    def test_trial_saves_verified_candidate_with_pretrial_recovery(self):
        class FakeAPI:
            organization = IdentityTests.organization
            pac_user = IdentityTests.user

            def __init__(self, row):
                self.row = row
                self.patch_count = 0

            def read(self, flow):
                return copy.deepcopy(self.row)

            def require_write_access(self, flow):
                pass

            def patch_clientdata(self, flow, clientdata, etag):
                if etag != self.row["@odata.etag"]:
                    raise updater.Stop("ETAG_DRIFT_STOP")
                self.patch_count += 1
                self.row["clientdata"] = clientdata
                self.row["@odata.etag"] = 'W/"9"'
                return 204

        flow = IdentityTests.flow
        row = {
            "workflowid": flow,
            "name": updater.FLOW_NAME,
            "_ownerid_value": IdentityTests.user,
            "statecode": 1,
            "statuscode": 2,
            "@odata.etag": 'W/"8"',
            "clientdata": json.dumps(self.current),
        }
        before = {"organization": IdentityTests.organization, "row": copy.deepcopy(row)}
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            (root / "after.json").write_text('{"status":"SAVED_AND_VERIFIED"}', encoding="utf-8")
            api = FakeAPI(copy.deepcopy(row))
            args = SimpleNamespace(
                target=IdentityTests.target,
                baseline_dir=root,
                protected_v2_candidate=root / "candidate.json",
                apply=True,
            )
            with (
                mock.patch.object(updater, "assert_outside_git"),
                mock.patch.object(updater, "read_protected_baseline", return_value=(before, row, self.protected, 'W/"1"', flow)),
                mock.patch.object(updater, "verify_v2_candidate_receipt"),
                mock.patch.object(updater, "API", return_value=api),
                mock.patch.object(updater, "protected_backup_root", return_value=root),
            ):
                updater.run_disabled_schema_trial(args)
            self.assertEqual(api.patch_count, 1)
            recovery = next(path for path in root.iterdir() if path.is_dir())
            self.assertEqual(updater.load_json(recovery / "before.json")["row"], row)
            self.assertEqual(
                updater.load_json(recovery / "after.json"),
                {"etag": 'W/"9"', "status": "SAVED_AND_VERIFIED"},
            )
            self.assertEqual(
                updater.clientdata_container(api.row), updater.load_json(recovery / "candidate.json")
            )


class ConcurrencyTests(unittest.TestCase):
    def test_windows_command_scripts_use_cmd_wrapper(self):
        with mock.patch.dict(updater.os.environ, {"COMSPEC": "cmd.exe"}):
            self.assertEqual(
                updater.command_prefix(
                    r"C:\Program Files\Azure CLI\az.cmd",
                    windows=True,
                ),
                ["cmd.exe", "/d", "/c", r"C:\Program Files\Azure CLI\az.cmd"],
            )
            self.assertEqual(
                updater.command_prefix(r"C:\Program Files\PAC\pac.exe", windows=True),
                [r"C:\Program Files\PAC\pac.exe"],
            )

    def test_requires_exact_etag_and_baseline_clientdata(self):
        baseline = {"schemaVersion": "1.0.0.0", "properties": {}}
        flow = "d17241d0-c4f1-4f4a-9c89-8161b13cbebf"
        baseline_row = {"statecode": 1, "statuscode": 2}
        current = {
            "workflowid": flow,
            "name": updater.FLOW_NAME,
            "statecode": 1,
            "statuscode": 2,
            "@odata.etag": 'W/"17"',
            "clientdata": json.dumps(baseline),
        }

        updater.assert_expected_current(current, flow, 'W/"17"', baseline_row, baseline)

        with self.assertRaises(updater.Stop):
            updater.assert_expected_current(current, flow, 'W/"18"', baseline_row, baseline)

        drifted = dict(current)
        drifted["clientdata"] = json.dumps({"unexpected": True})
        with self.assertRaises(updater.Stop):
            updater.assert_expected_current(drifted, flow, 'W/"17"', baseline_row, baseline)

    def test_validates_confirmed_target_shape(self):
        self.assertEqual(
            updater.target_url("https://synthetic.crm4.dynamics.com/"),
            "https://synthetic.crm4.dynamics.com",
        )
        with self.assertRaises(updater.Stop):
            updater.target_url("https://example.com")

    def test_rejects_flow_metadata_drift(self):
        baseline = {
            "workflowidunique": "a9b5b192-28da-4a56-a4a0-060ea013d8a1",
            "_ownerid_value": "a7e8d8e6-053c-4c79-a595-0a6779fcfdaa",
            "category": 5,
            "type": 1,
        }
        updater.assert_flow_metadata_preserved(baseline, dict(baseline))

        changed_owner = dict(baseline)
        changed_owner["_ownerid_value"] = "ec10ac2a-761f-4de6-ae5a-0479904e793b"
        with self.assertRaises(updater.Stop):
            updater.assert_flow_metadata_preserved(baseline, changed_owner)


class IdentityTests(unittest.TestCase):
    user = "a7e8d8e6-053c-4c79-a595-0a6779fcfdaa"
    organization = "544ab14a-e430-482a-80dd-242a239ead35"
    environment = "ca4b66cf-0404-4d3e-80f3-1039682fbf75"
    tenant = "27e66015-21d5-4c2b-bd56-4a80a8b22a34"
    subscription = "aa0f7df1-a147-490e-ac15-4fdb2d83ad3a"
    flow = "d17241d0-c4f1-4f4a-9c89-8161b13cbebf"
    target = "https://synthetic.crm4.dynamics.com"

    def setUp(self):
        self.account = {
            "id": self.subscription,
            "tenantId": self.tenant,
            "isDefault": True,
            "state": "Enabled",
            "user": {"type": "user", "name": "owner@example.test"},
        }
        self.who = {"UserId": self.user, "OrganizationId": self.organization}
        self.auth_organization = self.organization
        self.commands = []

    def run_cli(self, executable, arguments):
        self.commands.append(arguments)
        if arguments == ["org", "who"]:
            output = (
                f"Org URL: {self.target}\nUser ID: {self.user}\n"
                f"Org ID: {self.organization}\nEnvironment ID: {self.environment}\n"
                "User Email: owner@example.test\n"
            )
        elif arguments == ["auth", "who"]:
            output = (
                f"Tenant Id: {self.tenant}\nOrganization Id: {self.auth_organization}\n"
                f"Environment Id: {self.environment}\nUser: owner@example.test\n"
            )
        elif arguments == ["account", "show", "--output", "json"]:
            output = json.dumps(self.account)
        elif arguments[:2] == ["account", "get-access-token"]:
            output = json.dumps({"accessToken": "synthetic"})
        else:
            self.fail(f"Unexpected command: {arguments}")
        return SimpleNamespace(returncode=0, stdout=output)

    def make_api(self):
        with (
            mock.patch.object(updater, "cli_path", side_effect=lambda name: name),
            mock.patch.object(updater, "run_cli", side_effect=self.run_cli),
            mock.patch.object(updater.API, "call", return_value=(200, self.who)),
        ):
            return updater.API(self.target)

    def test_selected_subscription_does_not_depend_on_other_subscriptions(self):
        api = self.make_api()
        token_command = self.commands[-1]
        self.assertEqual(token_command[token_command.index("--subscription") + 1], self.subscription)
        self.assertNotIn(["account", "list", "--output", "json"], self.commands)
        updater.check_target_identity(
            api, {"organization": self.organization, "row": {"_ownerid_value": self.user}}
        )

    def test_rejects_missing_selection_wrong_account_and_wrong_tenant(self):
        for field, value in (
            ("isDefault", False),
            ("user", {"type": "user", "name": "other@example.test"}),
            ("tenantId", "b45b24eb-e9bb-4117-af0a-176d47466201"),
        ):
            with self.subTest(field=field):
                original = self.account[field]
                self.account[field] = value
                with self.assertRaises(updater.Stop):
                    self.make_api()
                self.account[field] = original

    def test_rejects_organization_and_owner_mismatch(self):
        self.auth_organization = "e03b040b-d94e-4c09-9cf9-41b23b9df629"
        with self.assertRaisesRegex(updater.Stop, "PAC_AUTH_IDENTITY_MISMATCH"):
            self.make_api()
        self.auth_organization = self.organization
        self.who["OrganizationId"] = "e03b040b-d94e-4c09-9cf9-41b23b9df629"
        with self.assertRaisesRegex(updater.Stop, "WHOAMI_IDENTITY_MISMATCH"):
            self.make_api()
        self.who["OrganizationId"] = self.organization
        api = self.make_api()
        with self.assertRaises(updater.Stop):
            updater.check_target_identity(
                api, {"organization": self.organization, "row": {"_ownerid_value": self.flow}}
            )

    def test_write_access_is_required_on_exact_flow(self):
        api = self.make_api()
        with mock.patch.object(api, "call", return_value=(200, {"AccessRights": "ReadAccess, WriteAccess"})) as call:
            api.require_write_access(self.flow)
        self.assertIn(f"systemusers({self.user})/Microsoft.Dynamics.CRM.RetrievePrincipalAccess", call.call_args.args[1])
        self.assertIn(self.flow, updater.urllib.parse.unquote(call.call_args.args[1]))
        with mock.patch.object(api, "call", return_value=(200, {"AccessRights": "ReadAccess"})):
            with self.assertRaisesRegex(updater.Stop, "FLOW_WRITE_ACCESS_MISSING"):
                api.require_write_access(self.flow)


class RollbackTests(unittest.TestCase):
    class FakeAPI:
        def __init__(self, row, organization):
            self.row = row
            self.organization = organization
            self.pac_user = row["_ownerid_value"]
            self.patch_count = 0

        def require_write_access(self, flow):
            pass

        def read(self, flow):
            return dict(self.row)

        def patch_clientdata(self, flow, clientdata, etag):
            if self.row["@odata.etag"] != etag:
                raise updater.Stop("ETAG_DRIFT_STOP")
            self.patch_count += 1
            self.row["clientdata"] = clientdata
            self.row["@odata.etag"] = 'W/"3"'
            return 204

    def make_backup(self, directory, etag):
        flow = "d17241d0-c4f1-4f4a-9c89-8161b13cbebf"
        organization = "544ab14a-e430-482a-80dd-242a239ead35"
        original = {"schemaVersion": "1.0.0.0", "version": "WADL-v1"}
        candidate = {"schemaVersion": "1.0.0.0", "version": "single-response"}
        row = {
            "workflowid": flow,
            "name": updater.FLOW_NAME,
            "_ownerid_value": IdentityTests.user,
            "statecode": 1,
            "statuscode": 2,
            "clientdata": json.dumps(original),
        }
        updater.save_new(
            directory / "before.json",
            {
                "target": "https://synthetic.crm4.dynamics.com",
                "organization": organization,
                "flow": flow,
                "row": row,
            },
        )
        updater.save_new(directory / "candidate.json", candidate)
        updater.save_new(directory / "after.json", {"etag": 'W/"2"'})
        current = dict(row)
        current["clientdata"] = json.dumps(candidate)
        current["@odata.etag"] = etag
        return current, organization

    def test_rolls_back_only_exact_candidate_and_etag(self):
        with tempfile.TemporaryDirectory() as temporary:
            directory = Path(temporary)
            current, organization = self.make_backup(directory, 'W/"2"')
            api = self.FakeAPI(current, organization)

            with mock.patch.object(updater, "API", return_value=api):
                updater.run_rollback(
                    SimpleNamespace(
                        target="https://synthetic.crm4.dynamics.com",
                        rollback_dir=directory,
                    )
                )

            self.assertEqual(api.patch_count, 1)
            self.assertEqual(
                json.loads(api.row["clientdata"])["version"],
                "WADL-v1",
            )
            self.assertEqual(
                json.loads((directory / "rollback.json").read_text(encoding="utf-8"))[
                    "status"
                ],
                "ROLLBACK_VERIFIED",
            )

    def test_rejects_rollback_when_etag_has_drifted(self):
        with tempfile.TemporaryDirectory() as temporary:
            directory = Path(temporary)
            current, organization = self.make_backup(directory, 'W/"9"')
            api = self.FakeAPI(current, organization)

            with mock.patch.object(updater, "API", return_value=api):
                with self.assertRaises(updater.Stop):
                    updater.run_rollback(
                        SimpleNamespace(
                            target="https://synthetic.crm4.dynamics.com",
                            rollback_dir=directory,
                        )
                    )

            self.assertEqual(api.patch_count, 0)

    def test_denied_write_access_prevents_rollback_patch(self):
        with tempfile.TemporaryDirectory() as temporary:
            directory = Path(temporary)
            current, organization = self.make_backup(directory, 'W/"2"')
            api = self.FakeAPI(current, organization)
            with (
                mock.patch.object(updater, "API", return_value=api),
                mock.patch.object(api, "require_write_access", side_effect=updater.Stop("FLOW_WRITE_ACCESS_MISSING")),
            ):
                with self.assertRaisesRegex(updater.Stop, "FLOW_WRITE_ACCESS_MISSING"):
                    updater.run_rollback(
                        SimpleNamespace(
                            target="https://synthetic.crm4.dynamics.com",
                            rollback_dir=directory,
                        )
                    )
            self.assertEqual(api.patch_count, 0)


if __name__ == "__main__":
    unittest.main()
