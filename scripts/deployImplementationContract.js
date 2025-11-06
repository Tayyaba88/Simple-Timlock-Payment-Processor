const { ethers } = require("hardhat");

async function main() {
    const implementation =  await hre.ethers.getContractFactory("contracts/EscrowPayments.sol:EscrowPayments");
    console.log("Deployment started");

    const Implementation = await implementation.deploy();

    await Implementation.waitForDeployment();

    const deployedAddress = await implementation.getAddress();
    console.log("Implementation contract deployed to:", deployedAddress);
}

main().catch((error) => {
  console.error(error);
  process.exitCode = 1;
});
