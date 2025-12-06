"use client"

import type React from "react"

import { useState } from "react"
import { signIn } from "next-auth/react"
import { Button } from "@/components/ui/button"
import { Input } from "@/components/ui/input"
import { Mail, Lock } from "lucide-react"

export function LoginForm() {
    const [email, setEmail] = useState("")
    const [password, setPassword] = useState("")
    const [isLoading, setIsLoading] = useState(false)
    const [message, setMessage] = useState("")

    const handleSubmit = async (e: React.FormEvent) => {
        e.preventDefault()
        setIsLoading(true)
        setMessage("")

        if (!email || !password) {
            setMessage("Please fill in all fields")
            setIsLoading(false)
            return
        }
        console.log("Attempting to sign in with:", email, password)

        try {
            const result = await signIn("credentials", {
                redirect: false,
                email: email.trim().toLowerCase(),
                password,
            })

            if (result?.error) {
                setMessage(result.error)
                return
            }

            setMessage(`✓ Login successful for ${email}`)
            setEmail("")
            setPassword("")
        } catch (error) {
            const err = error as Error
            setMessage(err.message || "Something went wrong")
        } finally {
            setIsLoading(false)
        }
    }

    return (
        <form onSubmit={handleSubmit} className="space-y-4">
            <div>
                <label className="block text-sm font-medium text-foreground mb-2">Email</label>
                <div className="relative">
                    <Mail className="absolute left-3 top-3 w-5 h-5 text-muted-foreground pointer-events-none" />
                    <Input
                        type="email"
                        placeholder="you@example.com"
                        value={email}
                        onChange={(e) => setEmail(e.target.value)}
                        className="pl-10"
                        disabled={isLoading}
                    />
                </div>
            </div>

            <div>
                <label className="block text-sm font-medium text-foreground mb-2">Password</label>
                <div className="relative">
                    <Lock className="absolute left-3 top-3 w-5 h-5 text-muted-foreground pointer-events-none" />
                    <Input
                        type="password"
                        placeholder="••••••••"
                        value={password}
                        onChange={(e) => setPassword(e.target.value)}
                        className="pl-10"
                        disabled={isLoading}
                    />
                </div>
            </div>

            {message && (
                <div
                    className={`p-3 rounded text-sm text-center ${message.includes("✓")
                            ? "bg-green-100 text-green-800 dark:bg-green-900 dark:text-green-200"
                            : "bg-red-100 text-red-800 dark:bg-red-900 dark:text-red-200"
                        }`}
                >
                    {message}
                </div>
            )}

            <Button type="submit" className="w-full" disabled={isLoading}>
                {isLoading ? "Signing in..." : "Sign in"}
            </Button>

            <button type="button" className="w-full text-sm text-primary hover:underline transition-all mt-2">
                Forgot password?
            </button>
        </form>
    )
}
