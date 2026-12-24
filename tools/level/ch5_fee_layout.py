"""The fee ledger on the pawnshop counter: found with the lamp (NE-586), readable again afterwards."""

LEDGER_OPENED = "ch5_fee_ledger_compared"
FEE_OBJECTS = {
    "fee_ledger": ("ⓛ", 58, "手續費存款總帳", "翻看手續費存款總帳"),
}
PROMPTS = {
    "翻看手續費存款總帳": ("Look through the fee savings ledger", "手数料の貯金の帳簿を見る"),
}


def gate_counter_objects(npcs):
    for ident in FEE_OBJECTS:
        npcs[f"ch5_{ident}"]["spawn_requires_flag"] = LEDGER_OPENED


def stage_counter(area):
    # The register sprite includes a lamp. The usable surface is 14 to 18 world units below the
    # sprite top; the open book lies flat between the lamp foot and the right end of the counter.
    area.prop("pawnshop_front__fee_ledger_flat", FEE_OBJECTS["fee_ledger"][1], dx=-12.5, dy=-18.5, support="prop",
              support_id="pawnshop_front__counter_register", support_x=52, support_dy=17.5)
