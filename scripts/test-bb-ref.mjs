import assert from 'node:assert/strict';
import { spawn, spawnSync } from 'node:child_process';
import { once } from 'node:events';
import { existsSync, mkdtempSync, readFileSync, rmSync } from 'node:fs';
import { createRequire } from 'node:module';
import { connect } from 'node:net';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { after, before, test } from 'node:test';
import { setTimeout } from 'node:timers/promises';

const root = process.env.AZTEC_DEVENV_ROOT;
const require = createRequire(join(root, '.state/bb-ref-test/package.json'));
const { Barretenberg, BackendType } = require('@aztec-foundation/bb.js');
const { Encoder, Decoder } = require('msgpackr');
const encoder = new Encoder({ useRecords: false });
const decoder = new Decoder({ useRecords: false });
const settings = {
  ipaAccumulation: false,
  oracleHashType: 'poseidon2',
  disableZk: true,
  optimizedSolidityVerifier: false,
};
let bb;

before(async () => {
  bb = await Barretenberg.new({ backend: BackendType.NativeUnixSocket, threads: 1 });
});
after(async () => await bb?.destroy());

test('v6 hashing and pipelined requests agree with the released Wasm implementation', async () => {
  const oracle = await Barretenberg.new({ backend: BackendType.Wasm, threads: 1, skipSrsInit: true });
  try {
    const inputs = [[], [Buffer.alloc(32)], [Buffer.alloc(32, 1), Buffer.alloc(32, 2)]];
    const expected = [];
    for (const fields of inputs) expected.push(await oracle.poseidon2Hash({ inputs: fields }));
    const actual = await Promise.all(inputs.map(fields => bb.poseidon2Hash({ inputs: fields })));
    assert.deepEqual(actual, expected);
  } finally {
    await oracle.destroy();
  }
});

test('v6 verifies an oracle UltraHonk proof and rejects a tampered proof', async () => {
  const fixture = join(root, 'bb-ref/tests/data/1117683/ultra/a_1_mul/nozk');
  const fields = file => {
    const bytes = readFileSync(join(fixture, file));
    assert.equal(bytes.length % 32, 0);
    return Array.from({ length: bytes.length / 32 }, (_, i) => bytes.subarray(i * 32, (i + 1) * 32));
  };
  const command = {
    verificationKey: readFileSync(join(fixture, 'vk')),
    publicInputs: fields('public_inputs'),
    proof: fields('proof'),
    settings,
  };
  assert.equal((await bb.circuitVerify(command)).verified, true);
  const proof = command.proof.map(field => Buffer.from(field));
  proof[Math.floor(proof.length / 2)][31] ^= 1;
  assert.equal((await bb.circuitVerify({ ...command, proof })).verified, false);
});

test('AVM proves, checks, and verifies a real fixture through the v6 client', async () => {
  const fixture = join(root, 'bb-ref/tests/data/1117683/avm');
  const inputs = readFileSync(join(fixture, 'avm_inputs.bin'));
  const publicInputs = encoder.pack(decoder.unpack(inputs).publicInputs);
  assert.equal((await bb.avmCheckCircuit({ inputs })).passed, true);
  const { proof } = await bb.avmProve({ inputs });
  assert.deepEqual(Buffer.concat(proof), readFileSync(join(fixture, 'proof.bin')));
  assert.equal((await bb.avmVerify({ proof, publicInputs })).verified, true);
  const badProof = proof.map(field => Buffer.from(field));
  // Match the upstream AVM corpus: change an evaluation without corrupting a curve point.
  badProof[proof.length - 10][31] ^= 1;
  assert.equal((await bb.avmVerify({ proof: badProof, publicInputs })).verified, false);

  const request = encoder.pack([['BbAvmVerify', { proof, public_inputs: publicInputs }]]);
  const header = Buffer.alloc(12);
  header.writeUInt32LE(request.length + 8);
  header.writeBigUInt64LE(1n, 4);
  const direct = spawnSync(join(root, 'bb-ref/target/release/bb-ref'), ['msgpack', 'run', '--input', '-'], {
    input: Buffer.concat([header, request]),
    timeout: 10_000,
  });
  assert.equal(direct.status, 0, direct.stderr.toString());
  assert.equal(direct.stdout.readBigUInt64LE(4), 1n);
  assert.deepEqual(decoder.unpack(direct.stdout.subarray(12)), ['BbAvmVerifyResponse', { verified: true }]);
});

function frame(command) {
  const payload = encoder.pack(command);
  const length = Buffer.alloc(4);
  length.writeUInt32LE(payload.length);
  return Buffer.concat([length, payload]);
}

function responses(bytes) {
  const result = [];
  let offset = 0;
  while (offset < bytes.length) {
    const size = bytes.readUInt32LE(offset);
    result.push(decoder.unpack(bytes.subarray(offset + 4, offset + 4 + size)));
    offset += 4 + size;
  }
  assert.equal(offset, bytes.length);
  return result;
}

test('stdin replay reports malformed requests and keeps the session usable', () => {
  const result = spawnSync(join(root, 'bb-ref/target/release/bb-ref'), ['msgpack-compat', 'run'], {
    input: Buffer.concat([
      frame([]),
      frame([['UnknownCommand', {}]]),
      frame([['Poseidon2Hash', { inputs: [Buffer.alloc(32)] }]]),
      frame([['Shutdown', {}]]),
    ]),
    timeout: 10_000,
  });
  assert.equal(result.status, 0, result.stderr.toString());
  const replies = responses(result.stdout);
  assert.equal(replies[0][0], 'ErrorResponse');
  assert.equal(replies[1][0], 'ErrorResponse');
  assert.equal(replies[2][0], 'Poseidon2HashResponse');
  assert.equal(replies[2][1].hash.length, 32);
  assert.equal(replies[3][0], 'ShutdownResponse');
});

test('a fragmented socket request succeeds and disconnect removes the socket', async () => {
  const dir = mkdtempSync(join(tmpdir(), 'bb-ref-test-'));
  const path = join(dir, 'bb.sock');
  const child = spawn(process.env.BB_BINARY_PATH, ['msgpack', 'run', '--input', path]);
  let socket;
  const exit = once(child, 'exit');
  try {
    for (let i = 0; !existsSync(path) && i < 100; i++) await setTimeout(50);
    assert.ok(existsSync(path), 'socket was not created');
    socket = connect(path);
    await once(socket, 'connect');
    const bytes = frame([['Poseidon2Hash', { inputs: [] }]]);
    const output = [];
    const response = new Promise(resolve => {
      let size = 0;
      socket.on('data', chunk => {
        output.push(chunk);
        size += chunk.length;
        const buffer = Buffer.concat(output);
        if (size >= 4 && size >= 4 + buffer.readUInt32LE()) resolve(buffer);
      });
    });
    for (const byte of bytes) {
      socket.write(Buffer.from([byte]));
      await setTimeout(1);
    }
    const timeout = new AbortController();
    const result = await Promise.race([
      response,
      setTimeout(5000, null, { signal: timeout.signal }).then(() => assert.fail('no socket response')),
    ]);
    timeout.abort();
    assert.equal(responses(result)[0][0], 'Poseidon2HashResponse');
    socket.end();
    assert.deepEqual(await exit, [0, null]);
    assert.equal(existsSync(path), false);
  } finally {
    socket?.destroy();
    child.kill();
    rmSync(dir, { recursive: true, force: true });
  }
});
