const hre = require("hardhat");

async function main() {
   // First deploying dummy token of erc20
    const dummyToken =  await hre.ethers.getContractFactory("contracts/DummyToken.sol:DummyToken");
    console.log("Deployment started");

    const DummyToken = await dummyToken.deploy();

    await DummyToken.waitForDeployment();

    const deployedAddressDummyToken = await DummyToken.getAddress();

    console.log("Dummy Token deployed to:", deployedAddressDummyToken);

    const escrowPayment =  await hre.ethers.getContractFactory("contracts/EscrowPayments.sol:EscrowPayments");

    console.log("Deployment started for main cotract");

    const EscrowPayment =  await upgrades.deployProxy(escrowPayment, [ 12 ], {
        initializer: "initialize",
    });

    await EscrowPayment.waitForDeployment();

    const deployedAddress = await EscrowPayment.getAddress();

    console.log("EscrowPayment deployed to", deployedAddress);
}

main().catch((error) => {
    console.error(error);
    process.exitCode = 1;
});