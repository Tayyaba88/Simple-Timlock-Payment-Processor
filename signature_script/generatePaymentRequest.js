const { ethers } = require("hardhat");
require("dotenv").config();

async function main() {
    console.log("🚀 Starting process...");

    const escrowPaymentAddress = "0x7439A88569EDe4220E1D92f9C12dbc66634f49dd"; // replace this with the current deployed address
    const provider = new ethers.JsonRpcProvider(process.env.BSC_TESTNET_RPC_URL); //replace this with the current rpc url

    const backendSigner = new ethers.Wallet(process.env.PRIVATE_KEY, provider); // replace this with verified signer private key of the wallet who will sign the message

    console.log("📌 Backend Signer:", backendSigner.address);

    const amount = ethers.parseEther("10"); // 10 Tokens
    const token = "0x746684AA1884E58afc9ac4C8EdCFeDdAe9088079"; //dummy token address
    const payer = "0x750D1affcA6432276319208bF13C4A78b4A48FB8"
    const merchant = "0x750D1affcA6432276319208bF13C4A78b4A48FB8"
    const expiry = Math.floor(Date.now() / 1000) + 24 * 60 * 60; //for testing only 24 hours expiry
    const id = 1;  // make it unique for each payment
    const salt = ethers.keccak256(ethers.toUtf8Bytes("salt-" + Math.random().toString()));

    const domain = {
        name: "EscrowPayments",
        version: "1",
        chainId: 97, // change it to the configured network id
        verifyingContract: escrowPaymentAddress,
    };

    const types = {
        PaymentRequest: [
            { name: "payer", type: "address" },
            { name: "merchant", type: "address" },
            { name: "token", type: "address" },
            { name: "id", type: "uint256" },
            { name: "amount", type: "uint256" },
            { name: "expiry", type: "uint256" },
            { name: "salt", type: "bytes32" }
        ]
    };

    const paymentData = { payer, merchant, token, id, amount, expiry, salt};
    console.log("🚀 ~ main ~ paymentData:", paymentData)

    const signature = await backendSigner.signTypedData(domain, types, paymentData);
    console.log("✍️ Signature:", signature);

    const recoveredSigner = ethers.verifyTypedData(domain, types, paymentData, signature);
    console.log("🔍 Recovered Signer:", recoveredSigner);

    if (recoveredSigner.toLowerCase() !== backendSigner.address.toLowerCase()) {
        throw new Error("❌ Signature verification failed!");
    }

    const encodedData = ethers.AbiCoder.defaultAbiCoder().encode(
        ["address", "address", "uint256", "uint256", "uint256", "bytes32"],
        [merchant, token, id, amount, expiry, salt]
    );

    console.log("Encoded Data:", encodedData);

    const decoded = ethers.AbiCoder.defaultAbiCoder().decode(
        ["address", "address", "uint256", "uint256", "uint256", "bytes32"],
        encodedData
    );

    console.log("Decoded merchant:", decoded[0].toString());
    console.log("Decoded token:", decoded[1].toString());
    console.log("Decoded id:", decoded[2].toString());
    console.log("Decoded amount:", decoded[3].toString());
    console.log("Decoded expiry:", decoded[4].toString());
    console.log("Decoded salt:", decoded[5].toString());
}

main().catch((error) => {
    console.error("🚨 Fatal Error:", error);
    process.exit(1);
});
