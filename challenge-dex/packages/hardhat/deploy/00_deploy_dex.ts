import { parseEther } from "viem";
import { artifacts, deployScript } from "../rocketh/deploy.js";

/**
 * Deploys "Balloons" and "DEX".
 *
 * On localhost, the deployer is a test account that is already funded.
 *
 * To deploy to a live network (e.g. `yarn deploy --network sepolia`), create a deployer account
 * with `yarn generate`, fund it, and check its balance with `yarn account`.
 */
export default deployScript(
  async ({ deploy, execute, namedAccounts }) => {
    const { deployer } = namedAccounts;

    const balloons = await deploy("Balloons", {
      account: deployer,
      artifact: artifacts.Balloons,
      args: [],
    });

    const dex = await deploy("DEX", {
      account: deployer,
      artifact: artifacts.DEX,
      args: [balloons.address],
    });

    // Send 10 BAL to the front-end wallet
    const frontendAddress = "0x3519Fe7663Ab3dee4Ce83472C6d8AeFE04e391Fb";
    await execute(balloons, { functionName: "transfer", args: [frontendAddress, parseEther("10")], account: deployer });

    // Small initial liquidity to save Sepolia ETH
    const initialLiquidity = parseEther("0.01");
    console.log("Approving DEX (" + dex.address + ") to take Balloons from main account...");
    await execute(balloons, { functionName: "approve", args: [dex.address, parseEther("100")], account: deployer });
    console.log("INIT exchange...");
    await execute(dex, { functionName: "init", args: [initialLiquidity], value: initialLiquidity, account: deployer });
  },
  // Tags are useful if you have multiple deploy files and only want to run one of them.
  // e.g. yarn deploy --tags DEX
  { tags: ["Balloons", "DEX"] },
);
