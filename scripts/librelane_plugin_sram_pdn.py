"""
LibreLane plugin: extend the tile's Metal4 power stripes over the IHP SRAM
macro (see odb_stripes.py for what the step does and why).

Based on Ken Pettit's librelane_plugin_prism_pdn.py from
https://github.com/kdp1965/ihp-um-janestreet-prism.

The root plugin loader imports this module. The "meta" block in src/config.json
runs the step right after OpenROAD.GeneratePDN.
"""
import os
import re
from dataclasses import replace
from decimal import Decimal
from pathlib import Path as FilePath

from librelane.common import Path
from librelane.config import Variable
from librelane.flows import Flow
from librelane.flows.classic import Classic
from librelane.logging import info
from librelane.steps import Step
from librelane.steps.odb import OdbpyStep

HERE = os.path.dirname(os.path.abspath(__file__))
SRAM = "RM_IHPSG13_1P_256x16_c2_bm_bist"


def trim_sram_obstructions(lef):
    # open only verified metal4 crossings between vdd and vddarray pin segments
    crossings = {start + Decimal("11.24") * i for start in (Decimal("4.26"), Decimal("151.05")) for i in range(8)}
    remaining = crossings.copy()
    in_obs = False
    layer = None
    lines = []
    for line in lef.splitlines(keepends=True):
        words = line.split()
        if words == ["OBS"]:
            in_obs = True
            layer = None
        elif in_obs and words == ["END"]:
            in_obs = False
        elif in_obs and words and words[0] == "LAYER":
            layer = words[1]
        elif in_obs and layer == "Metal4" and re.fullmatch(r"\s*RECT\s+[\d.]+\s+39\.085\s+[\d.]+\s+45\.205\s*;\s*", line):
            left, right = Decimal(words[1]), Decimal(words[3])
            inside = [x for x in remaining if left < x and x + Decimal("2.81") < right]
            if len(inside) != 1:
                raise ValueError(f"Unexpected {SRAM} Metal4 obstruction: {line.strip()}")
            x = inside[0]
            remaining.remove(x)
            lines.append(f"      RECT {left} 39.085 {x} 45.205 ;\n")
            lines.append(f"      RECT {x + Decimal('2.81')} 39.085 {right} 45.205 ;\n")
            continue
        lines.append(line)
    if remaining:
        raise ValueError(f"Missing {SRAM} Metal4 obstructions at expected crossings: {sorted(remaining)}")
    return "".join(lines)


@Flow.factory.register()
class SramClassic(Classic):
    def run(self, initial_state, **kwargs):
        macros = dict(self.config["MACROS"])
        macro = macros[SRAM]
        (source,) = macro.lef
        if self.config["PDK"] != "ihp-sg13cmos5l" or FilePath(source).name != f"{SRAM}.lef":
            raise ValueError(f"SramClassic requires the CMOS5L {SRAM} macro LEF")

        out_dir = FilePath(self.run_dir) / "trimmed_lef"
        out_dir.mkdir(exist_ok=True)
        output = out_dir / FilePath(source).name
        output.write_text(trim_sram_obstructions(FilePath(source).read_text()))
        macros[SRAM] = replace(macro, lef=[Path(str(output))])
        self.config = self.config.copy(MACROS=macros)
        if getattr(self, "config_resolved_path", None):
            FilePath(self.config_resolved_path).write_text(self.config.dumps())
        info(f"[SramClassic] Using {output} with 16 Metal4 power crossings")
        return super().run(initial_state, **kwargs)


@Step.factory.register()
class ExtendPowerStripes(OdbpyStep):
    id = "Project.ExtendPowerStripes"
    name = "Extend Power Stripes Over the IHP SRAM"

    config_vars = [
        Variable("EXTEND_STRIPES_LAYER", str, "The tile's vertical single-layer PDN layer, which is also the layer of the IHP SRAM's power columns.", default="Metal4"),
        Variable("EXTEND_STRIPES_CLEARANCE", Decimal, "Spacing kept between a drawn stripe and the tile's signal pins on the stripe layer.", units="µm", default=Decimal("0.24")),
        Variable("EXTEND_STRIPES_PIN_FACE_MARGIN", Decimal, "No rail via stack within this distance of a macro edge that carries pins (the stack would block the pins' escape); 0 leaves pdngen's stacks alone.", units="µm", default=Decimal("3")),
        Variable("EXTEND_STRIPES_SRAM_ARRAY_EVERY_OTHER", bool, "In each bit-cell array of an IHP SRAM, add a VPWR/VGND stripe pair on every other available pair position (the grid's pairs stay; the macro's standard-cell band is left as the grid gives it).", default=False),
    ]

    def get_script_path(self):
        return os.path.join(HERE, "odb_stripes.py")

    def get_command(self):
        cmd = super().get_command() + [
            "--layer", self.config["EXTEND_STRIPES_LAYER"],
            "--clearance", str(self.config["EXTEND_STRIPES_CLEARANCE"]),
            "--pin-face-margin", str(self.config["EXTEND_STRIPES_PIN_FACE_MARGIN"]),
        ]
        if self.config["EXTEND_STRIPES_SRAM_ARRAY_EVERY_OTHER"]:
            cmd += ["--sram-array-every-other"]
        return cmd
