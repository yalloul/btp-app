import { NextResponse } from "next/server";

import bcrypt from "bcryptjs";
import { prisma } from "@/lib/prisma";

export async function POST(req: Request) {
    const { name, email, password } = (await req.json()) as {
        name?: string
        email?: string
        password?: string
    }

    if (!name || !email || !password) {
        return NextResponse.json({ error: "Missing required fields" }, { status: 400 })
    }

    const existing = await prisma.user.findUnique({ where: { email } })
    if (existing) {
        return NextResponse.json({ error: "Email already registered" }, { status: 409 })
    }

    const hashed = await bcrypt.hash(password, 10)

    const user = await prisma.user.create({
        data: {
            name,
            email,
            password: hashed,
        },
        select: {
            id: true,
            name: true,
            email: true,
            createdAt: true,
        },
    })

    return NextResponse.json(user, { status: 201 })
}
