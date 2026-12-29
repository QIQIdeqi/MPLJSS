"""Greyford riverside extension. Use the same greedy baker as the original village."""
import greyford_crests
import greyford_garden
import greyford_market
import greyford_yard


def models():
    for module in (greyford_market, greyford_yard, greyford_garden, greyford_crests):
        for name, model in module.models():
            model.shadow_shell = name in {
                "bell_tower", "herb_awning", "fruit_awning", "fruit_cart",
                "apple", "goldleaf", "apricot", "wisteria", "spring",
                "stockade", "straw_captain", "straw_guard", "garland",
            }
            yield "greyford/" + name, model
