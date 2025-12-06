"use client"

import type React from "react"

import { useState } from "react"
import axios from "axios"
import { Button } from "@/components/ui/button"
import { Input } from "@/components/ui/input"
import { User, Mail, Lock, Check } from "lucide-react"

export function RegisterForm() {
    const [name, setName] = useState("")
    const [email, setEmail] = useState("")
    const [verificationEmail, setVerificationEmail] = useState("")
    const [password, setPassword] = useState("")
    const [confirmPassword, setConfirmPassword] = useState("")
    const [isLoading, setIsLoading] = useState(false)
    const [message, setMessage] = useState("")

    const handleSubmit = async (e: React.FormEvent) => {
        e.preventDefault()
        setIsLoading(true)
        setMessage("")

        // Validation
        if (!name || !email || !verificationEmail || !password || !confirmPassword) {
            setMessage("Please fill in all fields")
            setIsLoading(false)
            return
        }

        if (email !== verificationEmail) {
            setMessage("Emails do not match")
            setIsLoading(false)
            return
        }

        if (password !== confirmPassword) {
            setMessage("Passwords do not match")
            setIsLoading(false)
            return
        }

        if (password.length < 8) {
            setMessage("Password must be at least 8 characters")
            setIsLoading(false)
            return
        }

        try {
            const res = await axios.post<{ email?: string }>(
                "/api/auth/signup",
                { name, email, password },
                { headers: { "Content-Type": "application/json" } }
            )

            const createdEmail = res.data?.email || email

            setMessage(`✓ Account created successfully for ${createdEmail}`)
            setName("")
            setEmail("")
            setVerificationEmail("")
            setPassword("")
            setConfirmPassword("")
        } catch (error) {
            const axiosErr = error as unknown as {
                message?: string
                response?: { data?: { error?: string } }
            }
            const apiError = axiosErr.response?.data?.error
            setMessage(apiError || axiosErr.message || "Something went wrong")
        } finally {
            setIsLoading(false)
        }
    }

    return (
        <form onSubmit={handleSubmit} className="space-y-4">
            <div>
                <label className="block text-sm font-medium text-foreground mb-2">Full Name</label>
                <div className="relative">
                    <User className="absolute left-3 top-3 w-5 h-5 text-muted-foreground pointer-events-none" />
                    <Input
                        type="text"
                        placeholder="John Doe"
                        value={name}
                        onChange={(e) => setName(e.target.value)}
                        className="pl-10"
                        disabled={isLoading}
                    />
                </div>
            </div>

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
                <label className="block text-sm font-medium text-foreground mb-2">Verify Email</label>
                <div className="relative">
                    <Mail className="absolute left-3 top-3 w-5 h-5 text-muted-foreground pointer-events-none" />
                    <Input
                        type="email"
                        placeholder="you@example.com"
                        value={verificationEmail}
                        onChange={(e) => setVerificationEmail(e.target.value)}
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

            <div>
                <label className="block text-sm font-medium text-foreground mb-2">Confirm Password</label>
                <div className="relative">
                    <Check className="absolute left-3 top-3 w-5 h-5 text-muted-foreground pointer-events-none" />
                    <Input
                        type="password"
                        placeholder="••••••••"
                        value={confirmPassword}
                        onChange={(e) => setConfirmPassword(e.target.value)}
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
                {isLoading ? "Creating account..." : "Create account"}
            </Button>
        </form>
    )
}
