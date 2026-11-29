const express = require("express");
const fs = require("fs");
const path = require("path");

const app = express();

app.get("/FRobloxHub/:file", (req, res) => {
    const file = path.join(__dirname, "Source", req.params.file);

    if (!fs.existsSync(file)) return res.status(404).send("Not found");

    res.type("text/plain").send(fs.readFileSync(file, "utf8"));
});

app.listen(3332, () => console.log("Running on port 3332"));
