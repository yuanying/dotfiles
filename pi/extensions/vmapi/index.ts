// vmapi で VM を作る・一覧する・止める・消すツール。codemode のスクリプトからだけ呼ぶ (exposure "codemode")。
// 出力スキーマの状態の値は列挙で縛らない。vmapi が値やフィールドを足しても落ちないように (vmapi の ADR 0007)。
// API と token の扱いは client.ts。

import type { ExtensionAPI } from "@earendil-works/pi-coding-agent";
import { type TProperties, type TSchema, Type } from "typebox";
import { call, HOSTS, NAME_PATTERN } from "./client.ts";

const HOST = Type.Optional(
	Type.Enum(HOSTS, {
		type: "string",
		description: "Defaults to poissonnerie. For a VM on simone, pass simone on every call.",
	}),
);
const SIMONE_GUIDANCE = "For large VMs use simone. Ask the user before exceeding 48 GiB RAM, 400 GiB disk or 24 vCPUs in total per user there. Delete VMs when done.";

const NAMESPACE = {
	name: "vm",
	aliases: ["vmapi"],
	description: "Manage VMs and snapshots on poissonnerie (default) or simone (large VMs) through vmapi",
	instructions: [
		"Choose a host per call: poissonnerie (default, vm.poissonnerie.dev) or simone (vm.oeilvert.dev). Each vmapi lists only VMs it created on that host. Names are not checked across hosts.",
		SIMONE_GUIDANCE,
		"Every VM has an owner, the user that created it. Anyone sees every VM and its snapshots, but only the owner or an admin can start, stop, delete, snapshot or revert it; anyone else gets permission_denied (403). vm_whoami tells your user name and whether you are an admin. To work on your own VMs only, pass that name as owner to vm_list, or pick VMs by their owner.",
		"VM and snapshot names are DNS labels (lowercase letter first, then lowercase letters, digits and hyphens). A VM name is unique on the whole host, whoever owns it, and is also its hostname.",
		"vm_create is synchronous: it returns once the VM is defined and started, with the IP it was given (the lowest free one unless you pass ip). It does not wait for the guest: check readiness yourself, for example by retrying ssh to that IP until it answers. The first VM from an image also waits for the image download, which can take minutes.",
		"user_data is put into the cloud-init seed exactly as given, usually a document starting with #cloud-config (ssh keys, users, packages). Network and hostname are written by the server. Without user_data the VM gets an empty #cloud-config, so nobody can log in: pass at least an ssh key.",
		"Pick image from vm_images by name; you cannot supply an image of your own.",
		"vm_stop without force only asks the guest to shut down and returns at once: poll vm_get until state is shut_off, and stop with force if it does not stop in the time you allow. vm_start and vm_stop also succeed when the VM is already in that state. vm_delete forces a running VM off and removes its disk and snapshots: it cannot be undone.",
		"A snapshot of a running VM includes memory; vm_snapshot_revert returns the VM to the state it was in then and loses what was written since.",
		"Known state values: running, paused, shutting_down, shut_off, crashed, suspended, unknown. More may be added; treat an unknown one as other.",
		"Errors are thrown with .code (invalid_argument, permission_denied, not_found, already_exists, ip_in_use, ip_exhausted, unavailable, internal; more may be added) and .status. Branch on .code, not on the message. unavailable may succeed later.",
	].join("\n"),
};

const NAME = (description: string) => Type.String({ pattern: NAME_PATTERN, description });
const VM_NAME = NAME("The VM's name");
const SNAPSHOT_NAME = NAME("The snapshot's name");

const STATE = Type.String({
	description: "running, paused, shutting_down, shut_off, crashed, suspended or unknown; more may be added",
});

const VM = Type.Object({
	name: Type.String(),
	owner: Type.String({ description: "The user that created the VM" }),
	image: Type.String(),
	vcpus: Type.Integer(),
	memory_mib: Type.Integer(),
	disk_gib: Type.Integer(),
	ip: Type.String({ description: "IPv4 address, the VM's until it is deleted" }),
	state: STATE,
	created_at: Type.String({ description: "RFC 3339" }),
});

const SNAPSHOT = Type.Object({
	name: Type.String(),
	vm_state: Type.String({ description: "The VM's state when the snapshot was taken; reverting returns it there" }),
	created_at: Type.String({ description: "RFC 3339" }),
});

function result(value: object) {
	return {
		content: [{ type: "text" as const, text: JSON.stringify(value) }],
		structuredContent: value,
		details: undefined,
	};
}

const READ = { readOnlyHint: true, openWorldHint: true };
const CHANGE = { readOnlyHint: false, destructiveHint: false, idempotentHint: true, openWorldHint: true };
const DESTROY = { readOnlyHint: false, destructiveHint: true, idempotentHint: false, openWorldHint: true };

export default function (pi: ExtensionAPI) {
	function tool(definition: {
		name: string;
		label: string;
		description: string;
		parameters: TProperties;
		outputSchema: TSchema;
		annotations: object;
		run: (params: any, options: { host?: string; signal?: AbortSignal }) => Promise<object>;
	}) {
		const { run, parameters, ...rest } = definition;
		pi.registerTool({
			...rest,
			parameters: Type.Object({ host: HOST, ...parameters }),
			exposure: "codemode",
			namespace: NAMESPACE,
			async execute(_toolCallId, { host, ...params }, signal) {
				return result(await run(params, { host, signal }));
			},
		});
	}

	tool({
		name: "vm_whoami",
		label: "vm whoami",
		description: "Who you are to vmapi: your user name (the owner of the VMs you create) and whether you are an admin, who can operate anyone's VM.",
		parameters: {},
		outputSchema: Type.Object({ user: Type.String(), admin: Type.Boolean() }),
		annotations: READ,
		run: async (_params, options) => (await call("GET", ["whoami"], options)) as object,
	});

	tool({
		name: "vm_images",
		label: "vm images",
		description: "The OS images a VM can be created from, by name.",
		parameters: {},
		outputSchema: Type.Object({
			images: Type.Array(Type.Object({ name: Type.String(), description: Type.Optional(Type.String()) })),
		}),
		annotations: READ,
		run: async (_params, options) => (await call("GET", ["images"], options)) as object,
	});

	tool({
		name: "vm_list",
		label: "vm list",
		description: "List VMs on one host by name, optionally filtered by owner. Names can repeat across hosts.",
		parameters: {
			owner: Type.Optional(
				Type.String({ minLength: 1, description: "Only this owner's VMs, such as your own name from vm_whoami. An owner with no VMs gives an empty list" }),
			),
		},
		outputSchema: Type.Object({ vms: Type.Array(VM) }),
		annotations: READ,
		run: async (params, options) => (await call("GET", ["vms"], { ...options, query: { owner: params.owner } })) as object,
	});

	tool({
		name: "vm_get",
		label: "vm get",
		description: "Get a VM, with its owner, IP and current state.",
		parameters: { name: VM_NAME },
		outputSchema: VM,
		annotations: READ,
		run: async (params, options) => (await call("GET", ["vms", params.name], options)) as object,
	});

	tool({
		name: "vm_create",
		label: "vm create",
		description:
			`Create and start a VM and return its IP. Wait for ssh yourself. Names are unique only on the selected host. ${SIMONE_GUIDANCE}`,
		parameters: {
			name: NAME("Unique on the whole host; also the hostname"),
			image: NAME("An image name from vm_images"),
			vcpus: Type.Optional(Type.Integer({ minimum: 1, description: "Default 2" })),
			memory_mib: Type.Optional(Type.Integer({ minimum: 256, description: "Default 2048" })),
			disk_gib: Type.Optional(Type.Integer({ minimum: 1, description: "Default 20; not smaller than the image" })),
			ip: Type.Optional(
				Type.String({ description: "An unused IPv4 address inside the server's range. Omit it to get the lowest free one" }),
			),
			user_data: Type.Optional(
				Type.String({ description: "cloud-init user-data, used as it is: usually a #cloud-config document with an ssh key" }),
			),
		},
		outputSchema: VM,
		annotations: { readOnlyHint: false, destructiveHint: false, idempotentHint: false, openWorldHint: true },
		run: async (params, options) => (await call("POST", ["vms"], { ...options, body: params })) as object,
	});

	tool({
		name: "vm_start",
		label: "vm start",
		description: "Start a VM. Succeeds when it is already running.",
		parameters: { name: VM_NAME },
		outputSchema: VM,
		annotations: CHANGE,
		run: async (params, options) => (await call("POST", ["vms", params.name, "start"], options)) as object,
	});

	tool({
		name: "vm_stop",
		label: "vm stop",
		description:
			"Stop a VM. Without force the guest is only asked to shut down and the VM returned may still be running: poll vm_get until shut_off. With force it is turned off at once.",
		parameters: {
			name: VM_NAME,
			force: Type.Optional(Type.Boolean({ description: "Turn it off at once instead of asking the guest. Default false" })),
		},
		outputSchema: VM,
		annotations: CHANGE,
		run: async (params, options) =>
			(await call("POST", ["vms", params.name, "stop"], {
				...options,
				body: params.force === undefined ? undefined : { force: params.force },
			})) as object,
	});

	tool({
		name: "vm_delete",
		label: "vm delete",
		description: "Delete a VM with its disk and snapshots, forcing it off first. Cannot be undone.",
		parameters: { name: VM_NAME },
		outputSchema: Type.Object({ name: Type.String(), deleted: Type.Boolean() }),
		annotations: DESTROY,
		run: async (params, options) => {
			await call("DELETE", ["vms", params.name], options);
			return { name: params.name, deleted: true };
		},
	});

	tool({
		name: "vm_snapshots",
		label: "vm snapshots",
		description: "List the snapshots of a VM, oldest first.",
		parameters: { name: VM_NAME },
		outputSchema: Type.Object({ snapshots: Type.Array(SNAPSHOT) }),
		annotations: READ,
		run: async (params, options) => (await call("GET", ["vms", params.name, "snapshots"], options)) as object,
	});

	tool({
		name: "vm_snapshot_create",
		label: "vm snapshot create",
		description: "Take a snapshot of a VM. A running VM is paused while it is taken, and memory is included.",
		parameters: { name: VM_NAME, snapshot: SNAPSHOT_NAME },
		outputSchema: SNAPSHOT,
		annotations: { readOnlyHint: false, destructiveHint: false, idempotentHint: false, openWorldHint: true },
		run: async (params, options) =>
			(await call("POST", ["vms", params.name, "snapshots"], { ...options, body: { name: params.snapshot } })) as object,
	});

	tool({
		name: "vm_snapshot_delete",
		label: "vm snapshot delete",
		description: "Delete a snapshot of a VM.",
		parameters: { name: VM_NAME, snapshot: SNAPSHOT_NAME },
		outputSchema: Type.Object({ name: Type.String(), snapshot: Type.String(), deleted: Type.Boolean() }),
		annotations: DESTROY,
		run: async (params, options) => {
			await call("DELETE", ["vms", params.name, "snapshots", params.snapshot], options);
			return { name: params.name, snapshot: params.snapshot, deleted: true };
		},
	});

	tool({
		name: "vm_snapshot_revert",
		label: "vm snapshot revert",
		description:
			"Return a VM to a snapshot: running or off as it was then. What was written since is lost.",
		parameters: { name: VM_NAME, snapshot: SNAPSHOT_NAME },
		outputSchema: VM,
		annotations: DESTROY,
		run: async (params, options) =>
			(await call("POST", ["vms", params.name, "snapshots", params.snapshot, "revert"], options)) as object,
	});
}
