import { Socket } from "node:net";

let channel;

export function brokerSocket() { return channel; }

// The app sends the HTTP bearer token over the anonymous socket inherited as stdin.
export async function openControlBroker() {
  const socket = new Socket({ fd: 0, readable: true, writable: true });
  const token = await new Promise((resolve, reject) => {
    const timer = setTimeout(() => reject(new Error("Control broker handshake timed out")), 5000);
    const closed = () => { clearTimeout(timer); reject(new Error("Control broker disconnected")); };
    socket.once("end", closed);
    socket.once("error", closed);
    function readToken() {
      const bytes = socket.read(64);
      if (!bytes) return;
      clearTimeout(timer);
      socket.off("readable", readToken);
      socket.off("end", closed);
      socket.off("error", closed);
      resolve(bytes.toString("ascii"));
    }
    socket.on("readable", readToken);
  });
  if (!/^[a-f0-9]{64}$/i.test(token)) throw new Error("Invalid control broker handshake");
  socket.once("error", () => process.exit(1));
  socket.once("close", () => process.exit(1));
  channel = socket;
  return token;
}
