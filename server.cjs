const express = require("express");
const http = require("http");

const app = express();
const server = http.createServer(app);

const path = require('path');

app.use(express.static("public"));

app.use((req, res) => {
    res.status(404).sendFile(path.join(__dirname, 'public', '404.html'));
});

server.listen(
    931,
    "0.0.0.0",
    () => {

        console.log(
            `RSS server running on http://localhost:931`
        );

    }
);
