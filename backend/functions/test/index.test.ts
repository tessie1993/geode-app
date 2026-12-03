import { expect, it } from "vitest";
import * as functions from "../src/index";

it("exports exactly the two deployable functions", () => {
  expect(Object.keys(functions).sort()).toEqual(["playRtdn", "verifyPurchase"]);
});
