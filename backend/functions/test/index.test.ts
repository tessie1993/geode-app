import { expect, it } from "vitest";
import * as functions from "../src/index";

it("exports exactly the three deployable functions", () => {
  expect(Object.keys(functions).sort()).toEqual(["account", "playRtdn", "verifyPurchase"]);
});
