<?php

namespace App\Dto;

use Symfony\Component\Validator\Constraints as Assert;

/** Corpo do POST /api/users */
final class CreateUserRequest
{
    public function __construct(
        #[Assert\NotBlank(message: 'O e-mail é obrigatório.')]
        #[Assert\Email(message: 'E-mail inválido.')]
        public readonly string $email = '',

        #[Assert\NotBlank(message: 'A senha é obrigatória.')]
        #[Assert\Length(min: 6, minMessage: 'A senha deve ter pelo menos {{ limit }} caracteres.')]
        public readonly string $password = '',

        /** true para criar outro administrador */
        public readonly bool $admin = false,
    ) {
    }
}
