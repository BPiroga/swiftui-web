#!/usr/bin/env python3
"""Fixtures for the coverage tools: `python3 -I Tools/Coverage/test_coverage.py`.

surface.py infers an associated type (`Body`, `Iterator`) only for a type that conforms to a
protocol declaring it, report.py says which branches of `#if os(iOS)` the shards built, and
sweep.py imports Core Text implicitly for a file that calls it importing only UIKit.
"""
import json
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import report  # noqa: E402
import surface  # noqa: E402
import sweep  # noqa: E402


def symbol(pid, path, kind):
    return {"identifier": {"precise": pid}, "pathComponents": path, "kind": {"identifier": f"swift.{kind}"},
            "accessLevel": "public"}


def graph(symbols, relationships):
    return {"module": {"name": "SwiftUIWebCore"}, "symbols": symbols, "relationships": relationships}


def keys(g):
    with tempfile.TemporaryDirectory() as folder:
        Path(folder, "SwiftUIWebCore.symbols.json").write_text(json.dumps(g))
        return set(surface.collect(Path(folder), apple=False, group_by_folder=False)["all"])


class InferredAssociatedTypes(unittest.TestCase):
    def test_a_body_without_a_conformance_infers_nothing(self):
        got = keys(graph([symbol("s:Example", ["Example"], "struct"), symbol("s:Example.body", ["Example", "body"], "property"),
                          symbol("s:Example.make", ["Example", "makeIterator()"], "method")], []))
        self.assertNotIn("Example.Body", got)
        self.assertNotIn("Example.Iterator", got)

    def test_a_view_infers_its_body(self):
        got = keys(graph([symbol("s:View", ["View"], "protocol"), symbol("s:View.Body", ["View", "Body"], "associatedtype"),
                          symbol("s:Card", ["Card"], "struct"), symbol("s:Card.body", ["Card", "body"], "property")],
                         [{"kind": "conformsTo", "source": "s:Card", "target": "s:View"}]))
        self.assertIn("Card.Body", got)

    def test_a_refinement_and_the_standard_library_count(self):
        got = keys(graph([symbol("s:View", ["View"], "protocol"), symbol("s:View.Body", ["View", "Body"], "associatedtype"),
                          symbol("s:Fancy", ["FancyView"], "protocol"),
                          symbol("s:Card", ["Card"], "struct"), symbol("s:Card.body", ["Card", "body"], "property"),
                          symbol("s:List", ["Items"], "struct"), symbol("s:List.make", ["Items", "makeIterator()"], "method")],
                         [{"kind": "inheritsFrom", "source": "s:Fancy", "target": "s:View"},
                          {"kind": "conformsTo", "source": "s:Card", "target": "s:Fancy"},
                          {"kind": "conformsTo", "source": "s:List", "target": "s:Sk", "targetFallback": "Swift.RandomAccessCollection"}]))
        self.assertIn("Card.Body", got)
        self.assertIn("Items.Iterator", got)


class NestedAliases(unittest.TestCase):
    def alias(self, pid, path, target_pid, target_name):
        s = symbol(pid, path, "typealias")
        s["declarationFragments"] = [{"kind": "keyword", "spelling": "typealias"}, {"kind": "text", "spelling": " "},
                                     {"kind": "identifier", "spelling": path[-1]}, {"kind": "text", "spelling": " = "},
                                     {"kind": "typeIdentifier", "spelling": target_name, "preciseIdentifier": target_pid}]
        return s

    def test_an_alias_reaches_the_members_of_its_type(self):
        got = keys(graph([symbol("s:Font", ["Font"], "struct"), self.alias("s:Font.TextStyle", ["Font", "TextStyle"], "s:FTS", "FontTextStyle"),
                          symbol("s:FTS", ["FontTextStyle"], "enum"), symbol("s:FTS.body", ["FontTextStyle", "body"], "enum.case"),
                          self.alias("s:FTS.Kind", ["FontTextStyle", "Kind"], "s:K", "StyleKind"),
                          symbol("s:K", ["StyleKind"], "enum"), symbol("s:K.big", ["StyleKind", "big"], "enum.case")],
                         [{"kind": "conformsTo", "source": "s:FTS", "target": "s:SH"}]))
        self.assertIn("Font.TextStyle.body", got)
        self.assertIn("Font.TextStyle.hash(into:)", got)
        self.assertIn("Font.TextStyle.Kind.big", got)

    def test_an_alias_of_an_underscored_type(self):
        got = keys(graph([symbol("s:Scope", ["Scope"], "struct"), self.alias("s:Scope.Font", ["Scope", "FontAttribute"], "s:_F", "_FontAttribute"),
                          symbol("s:_F", ["_FontAttribute"], "enum"), symbol("s:_F.name", ["_FontAttribute", "name"], "property")],
                         [{"kind": "conformsTo", "source": "s:_F", "target": "s:SQ"}]))
        self.assertIn("Scope.FontAttribute.name", got)
        self.assertIn("Scope.FontAttribute.==(_:_:)", got)
        self.assertNotIn("_FontAttribute.name", got)
        self.assertNotIn("_FontAttribute.==(_:_:)", got)

    def test_an_alias_to_another_module_or_a_generic_adds_nothing(self):
        generic = self.alias("s:Box.Values", ["Box", "Values"], "s:Sa", "Array")
        generic["declarationFragments"] += [{"kind": "text", "spelling": "<"}, {"kind": "typeIdentifier", "spelling": "Int", "preciseIdentifier": "s:Si"},
                                            {"kind": "text", "spelling": ">"}]
        got = keys(graph([symbol("s:Box", ["Box"], "struct"), generic, symbol("s:Sa", ["Array"], "struct"),
                          symbol("s:Sa.count", ["Array", "count"], "property"),
                          self.alias("s:Box.Number", ["Box", "Number"], "s:Si", "Int")], []))
        self.assertNotIn("Box.Values.count", got)
        self.assertEqual({k for k in got if k.startswith("Box.Number.")}, set())


class IosRewriteLabel(unittest.TestCase):
    def render(self, shards):
        with tempfile.TemporaryDirectory() as folder:
            files = []
            for i, shard in enumerate(shards):
                f = Path(folder, f"shard{i}.json")
                f.write_text(json.dumps({"batch": i, "deps": "ok", **shard, "apps": [
                    {"name": f"App{i}", "repo": "o/r", "sha": "0" * 40, "targets": [{"module": "A", "status": "ok", "errors": []}]}]}))
                files.append(str(f))
            md, js = Path(folder, "r.md"), Path(folder, "r.json")
            subprocess.run([sys.executable, "-I", str(HERE / "report.py"), "--sweep", *files, "--md", str(md), "--json", str(js)],
                           check=True, capture_output=True)
            return md.read_text(), json.loads(js.read_text())

    def test_each_mode_is_named(self):
        for shards, mode, words in (([{"ios": True}, {"ios": True}], "on", "compile their iOS branch"),
                                    ([{"ios": False}], "off", "compile their non-iOS branch"),
                                    ([{}], "unknown", "is unknown"),
                                    ([{"ios": True}, {"ios": False}, {}], "mixed", "Mixed modes")):
            md, data = self.render(shards)
            self.assertEqual(data["ios_rewrite"], mode)
            self.assertIn(words, md)
            if mode != "off":
                self.assertNotIn("compile their non-iOS branch", md)

    def test_the_helper_names_mixed_batches(self):
        mode, text = report.ios_rewrite([{"batch": 0, "ios": True}, {"batch": 1, "ios": False}, {"batch": 2, "ios": True}])
        self.assertEqual(mode, "mixed")
        self.assertIn("batches 0, 2 with the iOS rewrite", text)
        self.assertIn("batch 1 without it", text)


class ImplicitCoreText(unittest.TestCase):
    def test_core_text_names_without_the_import(self):
        uses = "import UIKit\nlet line = CTLineCreateWithAttributedString(text)\nvar glyph: CGGlyph = 0\n"
        self.assertTrue(sweep.names_core_text_without_importing(uses))
        self.assertTrue(sweep.names_core_text_without_importing("let key = kCTFontAttributeName"))
        self.assertFalse(sweep.names_core_text_without_importing("import CoreText\n" + uses))
        self.assertFalse(sweep.names_core_text_without_importing("@preconcurrency import CoreText\n" + uses))
        # An app's own CT-named type, a member and a name in a longer word are not Core Text's.
        self.assertFalse(sweep.names_core_text_without_importing("final class CTButton {}\nlet x = a.CTFontSize\nlet y = myCGGlyph"))
        # Only the branch a wasm build compiles counts.
        self.assertFalse(sweep.names_core_text_without_importing("#if os(macOS)\nlet f = CTFontCreateWithName(n, 12, nil)\n#endif\n"))


class SystemLibxml2(unittest.TestCase):
    def module_map(self, text):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        Path(folder.name, "module.modulemap").write_text(text)
        return Path(folder.name)

    def test_kannas_libxml2_is_the_sdks(self):
        kanna = 'module libxml2 [system] {\n    link "xml2"\n    umbrella header "libxml2-kanna.h"\n    export *\n}\n'
        self.assertTrue(sweep.is_system_libxml2(self.module_map(kanna)))

    def test_another_module_name_or_library_is_not(self):
        self.assertFalse(sweep.is_system_libxml2(self.module_map('module CLibXML2 [system] {\n link "xml2"\n}\n')))
        self.assertFalse(sweep.is_system_libxml2(self.module_map('module libxml2 [system] {\n link "sqlite3"\n}\n')))
        self.assertFalse(sweep.is_system_libxml2(Path("/nonexistent-folder")))




class QualifiedCLibraryCalls(unittest.TestCase):
    def test_a_darwin_qualified_call_goes_through_foundation(self):
        text = "import SwiftUI\nextension CGFloat {\n    var acos: Angle { Darwin.acos(asDouble).radians }\n}"
        got = sweep.strip_imports(text, set())
        self.assertIn("Foundation.acos(asDouble)", got)
        # Each line keeps its number; the import comes last.
        self.assertEqual(got.split("\n")[2], "    var acos: Angle { Foundation.acos(asDouble).radians }")
        self.assertTrue(got.rstrip("\n").endswith("import Foundation // [sweep] the C library's functions"))

    def test_a_file_importing_foundation_gets_no_second_import(self):
        got = sweep.strip_imports("import Foundation\nlet x = Glibc.sqrt(2.0)", set())
        self.assertEqual(got, "import Foundation\nlet x = Foundation.sqrt(2.0)")

    def test_constants_and_other_modules_are_left_alone(self):
        text = "let c = MyDarwin.acos(1)\nlet m = Darwin.M_PI\nlet s = \"Darwin\""
        self.assertEqual(sweep.strip_imports(text, set()), text)

    def test_a_call_spelled_in_a_string_or_comment_is_left_alone(self):
        # Only the call in code goes through Foundation; the text the app shows keeps its words.
        text = 'import Foundation\nlet label = "Darwin.acos(1)" // Darwin.acos(x)\nlet x = Darwin.acos(1.0)'
        self.assertEqual(sweep.strip_imports(text, set()),
                         'import Foundation\nlet label = "Darwin.acos(1)" // Darwin.acos(x)\nlet x = Foundation.acos(1.0)')
        # A file whose only spelling is in a string gets no added import either.
        only = 'let label = "Darwin.acos(1)"'
        self.assertEqual(sweep.strip_imports(only, set()), only)


if __name__ == "__main__":
    unittest.main()
