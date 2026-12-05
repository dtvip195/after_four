import {
  AlertDialog,
  AlertDialogAction,
  AlertDialogCancel,
  AlertDialogContent,
  AlertDialogDescription,
  AlertDialogFooter,
  AlertDialogHeader,
  AlertDialogTitle,
  AlertDialogTrigger,
} from "@/components/ui/alert-dialog"
import { Button } from "@/components/ui/button"

import type { ComponentProps, ReactNode } from "react"

type ConfirmCommandButtonProps = {
  children: ReactNode
  confirmLabel: string
  description: string
  onConfirm: () => void
  title: string
  variant?: ComponentProps<typeof Button>["variant"]
  className?: string
  disabled?: boolean
}

function ConfirmCommandButton({
  children,
  className,
  confirmLabel,
  description,
  disabled,
  onConfirm,
  title,
  variant = "default",
}: ConfirmCommandButtonProps) {
  return (
    <AlertDialog>
      <AlertDialogTrigger asChild>
        <Button className={`min-h-target ${className ?? ""}`} disabled={disabled} variant={variant}>{children}</Button>
      </AlertDialogTrigger>
      <AlertDialogContent>
        <AlertDialogHeader>
          <AlertDialogTitle>{title}</AlertDialogTitle>
          <AlertDialogDescription>{description}</AlertDialogDescription>
        </AlertDialogHeader>
        <AlertDialogFooter>
          <AlertDialogCancel>Quay lại</AlertDialogCancel>
          <AlertDialogAction onClick={onConfirm}>{confirmLabel}</AlertDialogAction>
        </AlertDialogFooter>
      </AlertDialogContent>
    </AlertDialog>
  )
}

export { ConfirmCommandButton }
