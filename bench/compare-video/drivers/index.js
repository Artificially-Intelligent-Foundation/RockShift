// The compared tools, by id.
import osd from "./osd.js";
import skydive from "./skydive.js";
import freefall from "./freefall.js";
import { claude, deepseek, live } from "./brains.js";

// COMPARE_SET=brains: one OpenSkydive with three planners (brains.js) instead of three products.
export const TOOLS = { osd, skydive, freefall, live, claude, deepseek };
export const SET = process.env.COMPARE_SET === "brains" ? "brains" : "tools";
export const ORDER = SET === "brains" ? ["live", "claude", "deepseek"] : ["osd", "skydive", "freefall"];
